import 'dart:convert';

import 'package:sqflite_common/sqlite_api.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/security/crypto_service.dart';
import '../../core/utils/date_wib_formatter.dart';
import '../db/app_database.dart';
import '../models/audit_log_entry.dart';

/// Repositori log audit append-only berantai hash SHA-256.
class AuditRepository {
  AuditRepository({
    required AppDatabase database,
    required CryptoService cryptoService,
  })  : _appDb = database,
        _crypto = cryptoService;

  final AppDatabase _appDb;
  final CryptoService _crypto;
  final Uuid _uuid = const Uuid();

  /// Menghitung hash SHA-256 kanonis untuk satu baris `audit_log`.
  Future<String> computeEntryHash({
    required int seq,
    required String id,
    required int timestampMs,
    required String action,
    required String entityType,
    required String entityId,
    required String actorRole,
    required String payloadJson,
    required String prevHash,
  }) {
    final String canonical = <String>[
      seq.toString(),
      id,
      timestampMs.toString(),
      action,
      entityType,
      entityId,
      actorRole,
      payloadJson,
      prevHash,
    ].join('|');
    return _crypto.sha256Utf8Hex(canonical);
  }

  /// Menambahkan satu entri audit di dalam transaksi SQLite aktif.
  Future<AuditLogEntry> appendInTransaction(
    Transaction txn, {
    required String action,
    required String entityType,
    required String entityId,
    required String actorRole,
    required Map<String, Object?> payload,
    int? timestampMs,
  }) async {
    final List<Map<String, Object?>> lastRows = await txn.rawQuery(
      'SELECT seq, entry_hash FROM audit_log ORDER BY seq DESC LIMIT 1',
    );
    final int nextSeq = lastRows.isEmpty ? 1 : ((lastRows.first['seq']! as int) + 1);
    final String prevHash = lastRows.isEmpty
        ? AppConstants.genesisAuditHash
        : (lastRows.first['entry_hash']! as String);

    final String id = _uuid.v4();
    final int tsMs = timestampMs ?? DateWibFormatter.nowEpochMs();
    final String tsWib = DateWibFormatter.formatIsoWib(tsMs);
    final String payloadJson = jsonEncode(_sortMapKeys(payload));

    final String entryHash = await computeEntryHash(
      seq: nextSeq,
      id: id,
      timestampMs: tsMs,
      action: action,
      entityType: entityType,
      entityId: entityId,
      actorRole: actorRole,
      payloadJson: payloadJson,
      prevHash: prevHash,
    );

    final AuditLogEntry entry = AuditLogEntry(
      seq: nextSeq,
      id: id,
      timestampMs: tsMs,
      timestampWib: tsWib,
      action: action,
      entityType: entityType,
      entityId: entityId,
      actorRole: actorRole,
      payloadJson: payloadJson,
      prevHash: prevHash,
      entryHash: entryHash,
    );

    await txn.insert('audit_log', entry.toMap());
    return entry;
  }

  Future<List<AuditLogEntry>> listAll({int? limit}) async {
    final Database db = _appDb.executor;
    final List<Map<String, Object?>> rows = await db.query(
      'audit_log',
      orderBy: limit == null ? 'seq ASC' : 'seq DESC',
      limit: limit,
    );
    return rows.map(AuditLogEntry.fromMap).toList();
  }

  /// Memverifikasi keutuhan seluruh rantai hash SHA-256 pada tabel `audit_log`.
  Future<AuditChainVerificationResult> verifyChain() async {
    final List<AuditLogEntry> entries = await listAll();
    return verifyEntriesList(entries);
  }

  /// Memverifikasi urutan entri audit (digunakan pula saat validasi cadangan/snapshot).
  Future<AuditChainVerificationResult> verifyEntriesList(
    List<AuditLogEntry> entries,
  ) async {
    if (entries.isEmpty) {
      return const AuditChainVerificationResult(
        isValid: true,
        checkedCount: 0,
        headHash: AppConstants.genesisAuditHash,
        message: 'Belum ada entri log audit (status awal bersih).',
      );
    }

    String expectedPrevHash = AppConstants.genesisAuditHash;
    int expectedSeq = 1;

    for (final AuditLogEntry entry in entries) {
      if (entry.seq != expectedSeq) {
        return AuditChainVerificationResult(
          isValid: false,
          checkedCount: expectedSeq - 1,
          headHash: expectedPrevHash,
          brokenAtSeq: entry.seq,
          message:
              'Urutan nomor log audit terputus (diharapkan #$expectedSeq, ditemukan #${entry.seq}). Kemungkinan ada baris yang disisipkan atau dihapus di luar aplikasi.',
        );
      }

      if (entry.prevHash != expectedPrevHash) {
        return AuditChainVerificationResult(
          isValid: false,
          checkedCount: expectedSeq - 1,
          headHash: expectedPrevHash,
          brokenAtSeq: entry.seq,
          message:
              'Rantai hash sebelumnya tidak cocok pada entri #${entry.seq}. Riwayat audit kemungkinan telah diubah.',
        );
      }

      final String recomputed = await computeEntryHash(
        seq: entry.seq,
        id: entry.id,
        timestampMs: entry.timestampMs,
        action: entry.action,
        entityType: entry.entityType,
        entityId: entry.entityId,
        actorRole: entry.actorRole,
        payloadJson: entry.payloadJson,
        prevHash: entry.prevHash,
      );

      if (recomputed != entry.entryHash) {
        return AuditChainVerificationResult(
          isValid: false,
          checkedCount: expectedSeq - 1,
          headHash: expectedPrevHash,
          brokenAtSeq: entry.seq,
          message:
              'Hash integritas tidak cocok pada entri #${entry.seq}. Isi catatan log audit diduga dimodifikasi.',
        );
      }

      expectedPrevHash = entry.entryHash;
      expectedSeq++;
    }

    return AuditChainVerificationResult(
      isValid: true,
      checkedCount: entries.length,
      headHash: expectedPrevHash,
      message:
          'Seluruh ${entries.length} entri log audit utuh dan rantai hash SHA-256 valid.',
    );
  }

  Map<String, Object?> _sortMapKeys(Map<String, Object?> input) {
    final List<String> keys = input.keys.toList()..sort();
    final Map<String, Object?> sorted = <String, Object?>{};
    for (final String key in keys) {
      final Object? value = input[key];
      if (value is Map<String, Object?>) {
        sorted[key] = _sortMapKeys(value);
      } else {
        sorted[key] = value;
      }
    }
    return sorted;
  }
}
