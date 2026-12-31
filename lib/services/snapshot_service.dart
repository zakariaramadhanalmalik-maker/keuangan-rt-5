import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/app_constants.dart';
import '../core/errors/app_exceptions.dart';
import '../core/security/auth_service.dart';
import '../core/security/crypto_service.dart';
import '../core/security/role_guard.dart';
import '../core/utils/date_wib_formatter.dart';
import '../core/utils/input_validators.dart';
import '../data/db/app_database.dart';
import '../data/models/audit_log_entry.dart';
import '../data/models/finance_summary.dart';
import '../data/models/snapshot_metadata.dart';
import '../data/repositories/audit_repository.dart';
import '../data/repositories/finance_repository.dart';
import '../data/repositories/profile_repository.dart';

/// Layanan pertukaran snapshot terenkripsi (AES-256-GCM) DAN bertanda tangan
/// digital (Ed25519) antara perangkat Bendahara dan perangkat Pengurus Lain (Baca-Saja).
class SnapshotService {
  SnapshotService({
    required AppDatabase database,
    required FinanceRepository financeRepository,
    required AuditRepository auditRepository,
    required ProfileRepository profileRepository,
    required AuthService authService,
    required CryptoService cryptoService,
    required RoleGuard roleGuard,
    this.kdfIterations = AppConstants.backupPbkdf2Iterations,
  })  : _appDb = database,
        _finance = financeRepository,
        _audit = auditRepository,
        _profile = profileRepository,
        _auth = authService,
        _crypto = cryptoService,
        _roleGuard = roleGuard;

  final AppDatabase _appDb;
  final FinanceRepository _finance;
  final AuditRepository _audit;
  final ProfileRepository _profile;
  final AuthService _auth;
  final CryptoService _crypto;
  final RoleGuard _roleGuard;
  final int kdfIterations;
  final Uuid _uuid = const Uuid();

  /// Membuat snapshot baca-saja terenkripsi + bertanda tangan digital Ed25519.
  /// Hanya dapat dijalankan oleh perangkat Bendahara.
  Future<SnapshotExportResult> exportSignedEncryptedSnapshot({
    required String sharedPassphrase,
  }) async {
    _roleGuard.requireTreasurerWrite();
    final String validPass =
        InputValidators.validateStrongPassphrase(sharedPassphrase);

    final Ed25519KeyMaterial keys =
        await _auth.getOrCreateTreasurerSigningKeys();

    final Database db = _appDb.executor;
    final int currentSeq = await _profile.getLastSnapshotSeq();
    final int nextSeq = currentSeq + 1;
    final int nowMs = DateWibFormatter.nowEpochMs();
    final String exportedAtWib = DateWibFormatter.formatIsoWib(nowMs);
    final int schemaVersion = await _appDb.getSchemaVersion();

    final List<Map<String, Object?>> categories = await db.query(
      'categories',
      orderBy: 'id ASC',
    );
    final List<Map<String, Object?>> transactions = await db.query(
      'transactions',
      orderBy: 'created_at_ms ASC, id ASC',
    );
    final List<Map<String, Object?>> auditRows = await db.query(
      'audit_log',
      orderBy: 'seq ASC',
    );
    final FinanceSummary summary = await _finance.getSummary();
    final AuditChainVerificationResult chainResult =
        await _audit.verifyChain();
    if (!chainResult.isValid) {
      throw SecurityIntegrityException(
        'Snapshot dibatalkan karena integritas audit tidak valid: ${chainResult.message}',
      );
    }

    final Map<String, Object?> canonicalPayload = <String, Object?>{
      'rt_rw': AppConstants.rtRwLabel,
      'location': AppConstants.locationLabel,
      'schema_version': schemaVersion,
      'snapshot_seq': nextSeq,
      'exported_at_wib': exportedAtWib,
      'summary': <String, Object?>{
        'total_income_idr': summary.totalIncomeIdr,
        'total_expense_idr': summary.totalExpenseIdr,
        'balance_idr': summary.balanceIdr,
        'active_tx_count': summary.activeTransactionCount,
      },
      'audit_chain_head_hash': chainResult.headHash,
      'categories': categories,
      'transactions': transactions,
      'audit_log': auditRows,
    };

    final String canonicalJson = jsonEncode(canonicalPayload);
    final Uint8List plaintextBytes = Uint8List.fromList(utf8.encode(canonicalJson));
    final String payloadSha256 = await _crypto.sha256Hex(plaintextBytes);

    // Tanda tangan digital Ed25519 atas hash kanonis + metadata nomor urut
    final Uint8List signingMessage = Uint8List.fromList(
      utf8.encode(
        '${AppConstants.snapshotMagicHeader}|${AppConstants.snapshotFormatVersion}|$nextSeq|$payloadSha256',
      ),
    );
    final String signatureB64 = await _crypto.signEd25519Base64(
      message: signingMessage,
      privateSeedBase64: keys.privateSeedBase64,
    );

    // Enkripsi payload dengan AES-256-GCM agar aman dibagikan lewat WhatsApp
    final Uint8List salt = _crypto.randomBytes(AppConstants.kdfSaltLengthBytes);
    final SecretKey key = await _crypto.deriveKeyPbkdf2(
      secret: validPass,
      salt: salt,
      iterations: kdfIterations,
    );
    final String aad =
        '${AppConstants.snapshotMagicHeader}|${AppConstants.snapshotFormatVersion}|$nextSeq|${keys.publicKeyBase64}';
    final AesGcmEncryptedPayload encrypted = await _crypto.encryptAesGcm(
      plaintext: plaintextBytes,
      secretKey: key,
      aad: utf8.encode(aad),
    );

    final Map<String, Object?> envelope = <String, Object?>{
      'magic': AppConstants.snapshotMagicHeader,
      'format_version': AppConstants.snapshotFormatVersion,
      'schema_version': schemaVersion,
      'snapshot_seq': nextSeq,
      'exported_at_wib': exportedAtWib,
      'signer_public_key_b64': keys.publicKeyBase64,
      'signature_ed25519_b64': signatureB64,
      'payload_sha256': payloadSha256,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'kdf_iterations': kdfIterations,
      'salt_b64': base64.encode(salt),
      'cipher': 'AES-256-GCM',
      'nonce_b64': base64.encode(encrypted.nonce),
      'ciphertext_b64': base64.encode(encrypted.cipherText),
      'mac_b64': base64.encode(encrypted.mac),
    };

    // Simpan nomor urut snapshot terakhir & catat audit
    await db.transaction<void>((Transaction txn) async {
      await txn.update(
        'app_profile',
        <String, Object?>{
          'last_snapshot_seq': nextSeq,
          'treasurer_public_key_b64': keys.publicKeyBase64,
          'updated_at_ms': nowMs,
        },
        where: 'id = ?',
        whereArgs: <Object?>[1],
      );
      await _audit.appendInTransaction(
        txn,
        action: 'SNAPSHOT_EXPORT',
        entityType: 'snapshot',
        entityId: 'seq-$nextSeq',
        actorRole: _roleGuard.currentMode.code,
        timestampMs: nowMs,
        payload: <String, Object?>{
          'balance_idr': summary.balanceIdr,
          'payload_sha256': payloadSha256,
          'snapshot_seq': nextSeq,
          'tx_count': transactions.length,
        },
      );
    });

    return SnapshotExportResult(
      bytes: Uint8List.fromList(utf8.encode(jsonEncode(envelope))),
      snapshotSeq: nextSeq,
      signerFingerprint: keys.fingerprint,
      exportedAtWib: exportedAtWib,
    );
  }

  /// Mendekripsi, memverifikasi tanda tangan Ed25519, memeriksa hash SHA-256,
  /// anti-rollback `snapshot_seq`, serta menampilkan pratinjau sebelum diterapkan.
  Future<SnapshotImportPreview> verifyAndPreviewSnapshot({
    required Uint8List snapshotBytes,
    required String sharedPassphrase,
  }) async {
    _roleGuard.requireUnlocked();
    if (_roleGuard.currentMode.canWrite) {
      throw const AccessDeniedException(
        'Impor snapshot hanya digunakan pada Mode Pengurus Lain (Baca-Saja). Untuk Bendahara gunakan menu Pemulihan Cadangan.',
      );
    }

    if (snapshotBytes.isEmpty) {
      throw const BackupException('File snapshot kosong.');
    }
    if (snapshotBytes.length > AppConstants.maxImportFileSizeBytes) {
      throw const BackupException(
        'Ukuran file snapshot melebihi batas aman maksimum (25 MB).',
      );
    }

    final Map<String, Object?> envelope;
    try {
      final Object? decoded = jsonDecode(utf8.decode(snapshotBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const BackupException('Format file snapshot tidak valid.');
      }
      envelope = decoded.cast<String, Object?>();
    } on FormatException {
      throw const BackupException('File snapshot rusak atau bukan format JSON valid.');
    }

    if (envelope['magic'] != AppConstants.snapshotMagicHeader) {
      throw const BackupException(
        'File ini bukan snapshot resmi Keuangan RT 005 / RW 006.',
      );
    }
    if (envelope['format_version'] != AppConstants.snapshotFormatVersion) {
      throw const BackupException('Versi format snapshot tidak didukung.');
    }

    final int? seq = envelope['snapshot_seq'] as int?;
    final int? schemaVersion = envelope['schema_version'] as int?;
    final String? exportedAtWib = envelope['exported_at_wib'] as String?;
    final String? signerPubB64 = envelope['signer_public_key_b64'] as String?;
    final String? sigB64 = envelope['signature_ed25519_b64'] as String?;
    final String? expectedSha = envelope['payload_sha256'] as String?;
    final int? iterations = envelope['kdf_iterations'] as int?;
    final String? saltB64 = envelope['salt_b64'] as String?;
    final String? nonceB64 = envelope['nonce_b64'] as String?;
    final String? cipherB64 = envelope['ciphertext_b64'] as String?;
    final String? macB64 = envelope['mac_b64'] as String?;

    if (seq == null ||
        seq <= 0 ||
        schemaVersion == null ||
        schemaVersion > AppConstants.currentDbSchemaVersion ||
        exportedAtWib == null ||
        signerPubB64 == null ||
        sigB64 == null ||
        expectedSha == null ||
        iterations == null ||
        iterations < 10000 ||
        saltB64 == null ||
        nonceB64 == null ||
        cipherB64 == null ||
        macB64 == null) {
      throw const BackupException('Metadata file snapshot tidak lengkap atau tidak didukung.');
    }

    // Cek anti-rollback terhadap snapshot yang sudah pernah diimpor
    final int lastSeq = await _profile.getLastSnapshotSeq();
    if (seq < lastSeq) {
      throw SecurityIntegrityException(
        'Snapshot ditolak karena versi lebih lama (#$seq < #$lastSeq). Ini mencegah pemutaran ulang data lama.',
      );
    }

    // Cek konsistensi kunci publik Bendahara yang sudah dipasangkan
    final String? pairedPubKey = await _auth.getPairedTreasurerPublicKey();
    final bool isNewPairing = pairedPubKey == null || pairedPubKey.isEmpty;
    if (!isNewPairing && pairedPubKey != signerPubB64) {
      throw const SecurityIntegrityException(
        'Tanda tangan snapshot berasal dari perangkat yang BERBEDA dengan Bendahara yang sudah dipasangkan! Impor ditolak demi keamanan.',
      );
    }

    // Verifikasi tanda tangan digital Ed25519 terlebih dahulu
    final Uint8List signingMessage = Uint8List.fromList(
      utf8.encode(
        '${AppConstants.snapshotMagicHeader}|${AppConstants.snapshotFormatVersion}|$seq|$expectedSha',
      ),
    );
    final bool sigValid = await _crypto.verifyEd25519(
      message: signingMessage,
      signatureBase64: sigB64,
      publicKeyBase64: signerPubB64,
    );
    if (!sigValid) {
      throw const SecurityIntegrityException(
        'Verifikasi tanda tangan digital Ed25519 GAGAL! File snapshot telah dimodifikasi atau tidak asli.',
      );
    }

    // Dekripsi payload AES-256-GCM
    final SecretKey key = await _crypto.deriveKeyPbkdf2(
      secret: sharedPassphrase,
      salt: Uint8List.fromList(base64.decode(saltB64)),
      iterations: iterations,
    );
    final String aad =
        '${AppConstants.snapshotMagicHeader}|${AppConstants.snapshotFormatVersion}|$seq|$signerPubB64';
    final Uint8List plaintext;
    try {
      plaintext = await _crypto.decryptAesGcm(
        payload: AesGcmEncryptedPayload(
          nonce: Uint8List.fromList(base64.decode(nonceB64)),
          cipherText: Uint8List.fromList(base64.decode(cipherB64)),
          mac: Uint8List.fromList(base64.decode(macB64)),
        ),
        secretKey: key,
        aad: utf8.encode(aad),
      );
    } on SecretBoxAuthenticationError {
      throw const BackupException(
        'Dekripsi snapshot gagal: frasa sandi salah atau file telah dimodifikasi.',
      );
    }

    // Verifikasi hash SHA-256 isi plaintext
    final String actualSha = await _crypto.sha256Hex(plaintext);
    if (actualSha != expectedSha) {
      throw const SecurityIntegrityException(
        'Hash integritas SHA-256 snapshot tidak cocok. File ditolak.',
      );
    }

    final String canonicalJson = utf8.decode(plaintext);
    final Map<String, Object?> payloadMap =
        (jsonDecode(canonicalJson) as Map<String, dynamic>)
            .cast<String, Object?>();

    final List<Map<String, Object?>> transactions =
        (payloadMap['transactions'] as List<dynamic>)
            .map((dynamic e) => (e as Map<String, dynamic>).cast<String, Object?>())
            .toList();
    final List<Map<String, Object?>> auditRows =
        (payloadMap['audit_log'] as List<dynamic>)
            .map((dynamic e) => (e as Map<String, dynamic>).cast<String, Object?>())
            .toList();

    final AuditChainVerificationResult chainCheck =
        await _audit.verifyEntriesList(
      auditRows.map(AuditLogEntry.fromMap).toList(),
    );
    if (!chainCheck.isValid) {
      throw SecurityIntegrityException(
        'Rantai hash audit di dalam snapshot rusak: ${chainCheck.message}',
      );
    }

    final Map<String, Object?> summaryMap =
        (payloadMap['summary'] as Map<String, dynamic>).cast<String, Object?>();
    final String fingerprint =
        await _crypto.computePublicKeyFingerprintFromBase64(signerPubB64);

    return SnapshotImportPreview(
      snapshotSeq: seq,
      exportedAtWib: exportedAtWib,
      signerPublicKeyB64: signerPubB64,
      signerFingerprint: fingerprint,
      isNewPairing: isNewPairing,
      txCount: transactions.length,
      totalIncomeIdr: (summaryMap['total_income_idr'] as int?) ?? 0,
      totalExpenseIdr: (summaryMap['total_expense_idr'] as int?) ?? 0,
      balanceIdr: (summaryMap['balance_idr'] as int?) ?? 0,
      payloadSha256: actualSha,
      decryptedCanonicalJson: canonicalJson,
    );
  }

  /// Menerapkan pratinjau snapshot yang sudah terverifikasi ke database baca-saja lokal.
  Future<void> applyVerifiedSnapshot(SnapshotImportPreview preview) async {
    _roleGuard.requireUnlocked();
    if (_roleGuard.currentMode.canWrite) {
      throw const AccessDeniedException(
        'Perangkat Bendahara tidak boleh ditimpa oleh snapshot baca-saja.',
      );
    }

    final Map<String, Object?> payloadMap =
        (jsonDecode(preview.decryptedCanonicalJson) as Map<String, dynamic>)
            .cast<String, Object?>();
    final List<Map<String, Object?>> categories =
        (payloadMap['categories'] as List<dynamic>)
            .map((dynamic e) => (e as Map<String, dynamic>).cast<String, Object?>())
            .toList();
    final List<Map<String, Object?>> transactions =
        (payloadMap['transactions'] as List<dynamic>)
            .map((dynamic e) => (e as Map<String, dynamic>).cast<String, Object?>())
            .toList();
    final List<Map<String, Object?>> auditRows =
        (payloadMap['audit_log'] as List<dynamic>)
            .map((dynamic e) => (e as Map<String, dynamic>).cast<String, Object?>())
            .toList();

    final int nowMs = DateWibFormatter.nowEpochMs();
    final Database db = _appDb.executor;
    await db.transaction<void>((Transaction txn) async {
      await txn.execute('DROP TRIGGER IF EXISTS trg_transactions_no_delete');
      await txn.execute('DROP TRIGGER IF EXISTS trg_audit_no_delete');
      await txn.execute('DROP TRIGGER IF EXISTS trg_audit_no_update');

      await txn.delete('transactions');
      await txn.delete('audit_log');
      await txn.delete('categories');

      for (final Map<String, Object?> cat in categories) {
        await txn.insert('categories', cat);
      }
      for (final Map<String, Object?> tx in transactions) {
        await txn.insert('transactions', tx);
      }
      for (final Map<String, Object?> audit in auditRows) {
        await txn.insert('audit_log', audit);
      }

      await txn.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_transactions_no_delete
        BEFORE DELETE ON transactions
        BEGIN
          SELECT RAISE(ABORT, 'Hard delete transaksi keuangan dilarang. Gunakan pembatalan/void.');
        END;
      ''');
      await txn.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_audit_no_update
        BEFORE UPDATE ON audit_log
        BEGIN
          SELECT RAISE(ABORT, 'audit_log bersifat append-only dan tidak boleh diubah.');
        END;
      ''');
      await txn.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_audit_no_delete
        BEFORE DELETE ON audit_log
        BEGIN
          SELECT RAISE(ABORT, 'audit_log bersifat append-only dan tidak boleh dihapus.');
        END;
      ''');

      await txn.insert(
        'snapshot_imports',
        <String, Object?>{
          'id': _uuid.v4(),
          'snapshot_seq': preview.snapshotSeq,
          'exported_at_wib': preview.exportedAtWib,
          'signer_public_key_b64': preview.signerPublicKeyB64,
          'payload_sha256': preview.payloadSha256,
          'tx_count': preview.txCount,
          'balance_idr': preview.balanceIdr,
          'imported_at_ms': nowMs,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      await txn.update(
        'app_profile',
        <String, Object?>{
          'treasurer_public_key_b64': preview.signerPublicKeyB64,
          'last_snapshot_seq': preview.snapshotSeq,
          'updated_at_ms': nowMs,
        },
        where: 'id = ?',
        whereArgs: <Object?>[1],
      );
    });

    await _auth.setPairedTreasurerPublicKey(preview.signerPublicKeyB64);
  }
}

class SnapshotExportResult {
  const SnapshotExportResult({
    required this.bytes,
    required this.snapshotSeq,
    required this.signerFingerprint,
    required this.exportedAtWib,
  });

  final Uint8List bytes;
  final int snapshotSeq;
  final String signerFingerprint;
  final String exportedAtWib;
}
