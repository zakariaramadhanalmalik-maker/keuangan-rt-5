import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:sqflite_common/sqlite_api.dart';

import '../core/constants/app_constants.dart';
import '../core/errors/app_exceptions.dart';
import '../core/security/crypto_service.dart';
import '../core/security/role_guard.dart';
import '../core/utils/date_wib_formatter.dart';
import '../core/utils/input_validators.dart';
import '../data/db/app_database.dart';
import '../data/models/audit_log_entry.dart';
import '../data/repositories/audit_repository.dart';

/// Layanan cadangan & pemulihan terenkripsi penuh AES-256-GCM + PBKDF2-HMAC-SHA256.
/// Validasi dilakukan sepenuhnya di memori/area sementara sebelum mengganti database aktif.
class BackupService {
  BackupService({
    required AppDatabase database,
    required AuditRepository auditRepository,
    required CryptoService cryptoService,
    required RoleGuard roleGuard,
    this.kdfIterations = AppConstants.backupPbkdf2Iterations,
  })  : _appDb = database,
        _audit = auditRepository,
        _crypto = cryptoService,
        _roleGuard = roleGuard;

  final AppDatabase _appDb;
  final AuditRepository _audit;
  final CryptoService _crypto;
  final RoleGuard _roleGuard;
  final int kdfIterations;

  /// Mengekspor seluruh isi buku besar terenkripsi ke byte file `.rtbak`.
  Future<Uint8List> exportEncryptedBackupBytes({
    required String passphrase,
  }) async {
    _roleGuard.requireUnlocked();
    final String validPass = InputValidators.validateStrongPassphrase(passphrase);

    final Database db = _appDb.executor;
    final List<Map<String, Object?>> categories = await db.query(
      'categories',
      orderBy: 'id ASC',
    );
    final List<Map<String, Object?>> transactions = await db.query(
      'transactions',
      orderBy: 'created_at_ms ASC, id ASC',
    );
    final List<Map<String, Object?>> auditLogs = await db.query(
      'audit_log',
      orderBy: 'seq ASC',
    );
    final List<Map<String, Object?>> profiles = await db.query(
      'app_profile',
      where: 'id = ?',
      whereArgs: <Object?>[1],
    );

    final String exportedAtWib = DateWibFormatter.formatIsoWibNow();
    final int schemaVersion = await _appDb.getSchemaVersion();

    final Map<String, Object?> payloadMap = <String, Object?>{
      'schema_version': schemaVersion,
      'rt_rw': AppConstants.rtRwLabel,
      'location': AppConstants.locationLabel,
      'exported_at_wib': exportedAtWib,
      'profile': profiles.isEmpty ? null : profiles.first,
      'categories': categories,
      'transactions': transactions,
      'audit_log': auditLogs,
    };

    final String canonicalJson = jsonEncode(payloadMap);
    final Uint8List plaintextBytes = Uint8List.fromList(utf8.encode(canonicalJson));
    final String payloadSha256 = await _crypto.sha256Hex(plaintextBytes);

    final Uint8List salt = _crypto.randomBytes(AppConstants.kdfSaltLengthBytes);
    final SecretKey key = await _crypto.deriveKeyPbkdf2(
      secret: validPass,
      salt: salt,
      iterations: kdfIterations,
    );

    final String aadString =
        '${AppConstants.backupMagicHeader}|${AppConstants.backupFormatVersion}|$schemaVersion';
    final AesGcmEncryptedPayload encrypted = await _crypto.encryptAesGcm(
      plaintext: plaintextBytes,
      secretKey: key,
      aad: utf8.encode(aadString),
    );

    final Map<String, Object?> envelope = <String, Object?>{
      'magic': AppConstants.backupMagicHeader,
      'format_version': AppConstants.backupFormatVersion,
      'schema_version': schemaVersion,
      'created_at_wib': exportedAtWib,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'kdf_iterations': kdfIterations,
      'salt_b64': base64.encode(salt),
      'cipher': 'AES-256-GCM',
      'nonce_b64': base64.encode(encrypted.nonce),
      'ciphertext_b64': base64.encode(encrypted.cipherText),
      'mac_b64': base64.encode(encrypted.mac),
      'payload_sha256': payloadSha256,
    };

    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  /// Memvalidasi dan memulihkan file cadangan `.rtbak`.
  /// Jika frasa sandi salah, tag GCM gagal, SHA-256 rusak, atau rantai hash audit putus,
  /// seluruh impor dibatalkan dan database aktif TIDAK disentuh sama sekali.
  Future<BackupRestoreResult> restoreFromEncryptedBackupBytes({
    required Uint8List backupBytes,
    required String passphrase,
  }) async {
    _roleGuard.requireTreasurerWrite();

    if (backupBytes.isEmpty) {
      throw const BackupException('File cadangan kosong.');
    }
    if (backupBytes.length > AppConstants.maxImportFileSizeBytes) {
      throw const BackupException(
        'Ukuran file cadangan melebihi batas aman maksimum (25 MB).',
      );
    }

    final Map<String, Object?> envelope;
    try {
      final Object? decoded = jsonDecode(utf8.decode(backupBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const BackupException('Struktur file cadangan tidak valid.');
      }
      envelope = decoded.cast<String, Object?>();
    } on FormatException {
      throw const BackupException('Format file cadangan rusak atau bukan JSON valid.');
    }

    if (envelope['magic'] != AppConstants.backupMagicHeader) {
      throw const BackupException(
        'File ini bukan cadangan resmi Keuangan RT 005 / RW 006.',
      );
    }
    if (envelope['format_version'] != AppConstants.backupFormatVersion) {
      throw const BackupException('Versi format file cadangan tidak didukung.');
    }
    final int? schemaVersion = envelope['schema_version'] as int?;
    if (schemaVersion == null ||
        schemaVersion > AppConstants.currentDbSchemaVersion) {
      throw const BackupException(
        'Versi skema cadangan lebih baru dari versi aplikasi ini. Perbarui aplikasi terlebih dahulu.',
      );
    }

    final int? iterations = envelope['kdf_iterations'] as int?;
    final String? saltB64 = envelope['salt_b64'] as String?;
    final String? nonceB64 = envelope['nonce_b64'] as String?;
    final String? cipherB64 = envelope['ciphertext_b64'] as String?;
    final String? macB64 = envelope['mac_b64'] as String?;
    final String? expectedSha = envelope['payload_sha256'] as String?;

    if (iterations == null ||
        iterations < 10000 ||
        saltB64 == null ||
        nonceB64 == null ||
        cipherB64 == null ||
        macB64 == null ||
        expectedSha == null) {
      throw const BackupException(
        'Metadata enkripsi pada file cadangan tidak lengkap.',
      );
    }

    final Uint8List salt;
    final Uint8List nonce;
    final Uint8List cipherText;
    final Uint8List mac;
    try {
      salt = Uint8List.fromList(base64.decode(saltB64));
      nonce = Uint8List.fromList(base64.decode(nonceB64));
      cipherText = Uint8List.fromList(base64.decode(cipherB64));
      mac = Uint8List.fromList(base64.decode(macB64));
    } on FormatException {
      throw const BackupException('Data terenkripsi pada file cadangan rusak.');
    }

    final SecretKey key = await _crypto.deriveKeyPbkdf2(
      secret: passphrase,
      salt: salt,
      iterations: iterations,
    );

    final String aadString =
        '${AppConstants.backupMagicHeader}|${AppConstants.backupFormatVersion}|$schemaVersion';

    final Uint8List plaintext;
    try {
      plaintext = await _crypto.decryptAesGcm(
        payload: AesGcmEncryptedPayload(
          nonce: nonce,
          cipherText: cipherText,
          mac: mac,
        ),
        secretKey: key,
        aad: utf8.encode(aadString),
      );
    } on SecretBoxAuthenticationError {
      throw const BackupException(
        'Dekripsi gagal: frasa sandi salah atau file cadangan telah dimodifikasi.',
      );
    }

    final String actualSha = await _crypto.sha256Hex(plaintext);
    if (actualSha != expectedSha) {
      throw const SecurityIntegrityException(
        'Hash integritas SHA-256 tidak cocok. File cadangan ditolak.',
      );
    }

    final Map<String, Object?> payloadMap;
    try {
      final Object? parsed = jsonDecode(utf8.decode(plaintext));
      if (parsed is! Map<String, dynamic>) {
        throw const BackupException('Isi cadangan tidak valid.');
      }
      payloadMap = parsed.cast<String, Object?>();
    } on FormatException {
      throw const BackupException('Isi cadangan tidak dapat dibaca.');
    }

    final List<Map<String, Object?>> categories =
        _extractRowList(payloadMap['categories'], 'categories');
    final List<Map<String, Object?>> transactions =
        _extractRowList(payloadMap['transactions'], 'transactions');
    final List<Map<String, Object?>> auditRows =
        _extractRowList(payloadMap['audit_log'], 'audit_log');

    _validateTransactionRows(transactions, categories);

    final List<AuditLogEntry> auditEntries =
        auditRows.map(AuditLogEntry.fromMap).toList();
    final AuditChainVerificationResult chainCheck =
        await _audit.verifyEntriesList(auditEntries);
    if (!chainCheck.isValid) {
      throw SecurityIntegrityException(
        'Rantai hash audit pada file cadangan tidak valid: ${chainCheck.message}',
      );
    }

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

      await _audit.appendInTransaction(
        txn,
        action: 'BACKUP_RESTORE',
        entityType: 'system',
        entityId: 'database',
        actorRole: _roleGuard.currentMode.code,
        payload: <String, Object?>{
          'payload_sha256': actualSha,
          'restored_audit_count': auditRows.length,
          'restored_tx_count': transactions.length,
        },
      );
    });

    return BackupRestoreResult(
      restoredTransactions: transactions.length,
      restoredCategories: categories.length,
      restoredAuditEntries: auditRows.length,
    );
  }

  List<Map<String, Object?>> _extractRowList(Object? raw, String fieldName) {
    if (raw is! List<dynamic>) {
      throw BackupException('Daftar "$fieldName" pada cadangan tidak valid.');
    }
    return raw.map((dynamic e) {
      if (e is! Map<String, dynamic>) {
        throw BackupException('Baris "$fieldName" pada cadangan rusak.');
      }
      return e.cast<String, Object?>();
    }).toList();
  }

  void _validateTransactionRows(
    List<Map<String, Object?>> transactions,
    List<Map<String, Object?>> categories,
  ) {
    final Set<int> categoryIds = categories
        .map((Map<String, Object?> c) => c['id'] as int?)
        .whereType<int>()
        .toSet();

    for (final Map<String, Object?> tx in transactions) {
      final int? amount = tx['amount_idr'] as int?;
      if (amount == null || amount <= 0 || amount > AppConstants.maxAmountIdr) {
        throw const BackupException(
          'Ditemukan transaksi dengan nominal tidak valid di dalam file cadangan.',
        );
      }
      final String? txType = tx['tx_type'] as String?;
      if (txType != 'IN' && txType != 'OUT') {
        throw const BackupException('Jenis transaksi di dalam cadangan tidak valid.');
      }
      final String? txDate = tx['tx_date'] as String?;
      if (txDate == null || !DateWibFormatter.isValidStorageDate(txDate)) {
        throw const BackupException('Tanggal transaksi di dalam cadangan tidak valid.');
      }
      final int? catId = tx['category_id'] as int?;
      if (catId == null || !categoryIds.contains(catId)) {
        throw const BackupException(
          'Referensi kategori pada transaksi cadangan tidak cocok.',
        );
      }
    }
  }
}

class BackupRestoreResult {
  const BackupRestoreResult({
    required this.restoredTransactions,
    required this.restoredCategories,
    required this.restoredAuditEntries,
  });

  final int restoredTransactions;
  final int restoredCategories;
  final int restoredAuditEntries;
}
