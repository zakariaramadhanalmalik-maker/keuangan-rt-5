import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:keuangan_rt_005_rw_006/core/constants/app_constants.dart';
import 'package:keuangan_rt_005_rw_006/core/errors/app_exceptions.dart';
import 'package:keuangan_rt_005_rw_006/core/security/auth_service.dart';
import 'package:keuangan_rt_005_rw_006/core/security/crypto_service.dart';
import 'package:keuangan_rt_005_rw_006/core/security/role_guard.dart';
import 'package:keuangan_rt_005_rw_006/core/security/secure_storage_service.dart';
import 'package:keuangan_rt_005_rw_006/data/db/app_database.dart';
import 'package:keuangan_rt_005_rw_006/data/db/db_migrations.dart';
import 'package:keuangan_rt_005_rw_006/data/models/category.dart';
import 'package:keuangan_rt_005_rw_006/data/models/finance_summary.dart';
import 'package:keuangan_rt_005_rw_006/data/models/snapshot_metadata.dart';
import 'package:keuangan_rt_005_rw_006/data/repositories/audit_repository.dart';
import 'package:keuangan_rt_005_rw_006/data/repositories/finance_repository.dart';
import 'package:keuangan_rt_005_rw_006/data/repositories/profile_repository.dart';
import 'package:keuangan_rt_005_rw_006/services/backup_service.dart';
import 'package:keuangan_rt_005_rw_006/services/snapshot_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemStore implements KeyValueSecretStore {
  final Map<String, String> _m = <String, String>{};
  @override
  Future<void> delete(String key) async => _m.remove(key);
  @override
  Future<void> deleteAll() async => _m.clear();
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}

Future<AppDatabase> _openInMemDb() async {
  final Database raw = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: DbMigrations.latestVersion,
      onConfigure: (Database db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: DbMigrations.runCreate,
    ),
  );
  return AppDatabase.fromExisting(raw);
}

void main() {
  sqfliteFfiInit();

  test('Siklus backup/restore AES-256-GCM menolak sandi salah dan file dimodifikasi', () async {
    final CryptoService crypto = CryptoService();
    final AppDatabase srcDb = await _openInMemDb();
    final RoleGuard srcGuard =
        RoleGuard(initialMode: AppRoleMode.treasurer, initialUnlocked: true);
    final AuditRepository srcAudit =
        AuditRepository(database: srcDb, cryptoService: crypto);
    final FinanceRepository srcFinance = FinanceRepository(
      database: srcDb,
      auditRepository: srcAudit,
      roleGuard: srcGuard,
    );
    final BackupService srcBackup = BackupService(
      database: srcDb,
      auditRepository: srcAudit,
      cryptoService: crypto,
      roleGuard: srcGuard,
      kdfIterations: 10000,
    );

    final List<CategoryItem> cats =
        await srcFinance.getCategories(type: TransactionType.income);
    await srcFinance.createTransaction(
      type: TransactionType.income,
      categoryId: cats.first.id,
      txDate: '2026-12-10',
      description: 'Kas kumpulan warga',
      amountIdr: 500000,
    );

    final Uint8List backupBytes = await srcBackup.exportEncryptedBackupBytes(
      passphrase: 'RT005Aman2026',
    );

    // Target DB kosong
    final AppDatabase dstDb = await _openInMemDb();
    final RoleGuard dstGuard =
        RoleGuard(initialMode: AppRoleMode.treasurer, initialUnlocked: true);
    final AuditRepository dstAudit =
        AuditRepository(database: dstDb, cryptoService: crypto);
    final FinanceRepository dstFinance = FinanceRepository(
      database: dstDb,
      auditRepository: dstAudit,
      roleGuard: dstGuard,
    );
    final BackupService dstBackup = BackupService(
      database: dstDb,
      auditRepository: dstAudit,
      cryptoService: crypto,
      roleGuard: dstGuard,
      kdfIterations: 10000,
    );

    // Sandi salah wajib ditolak
    await expectLater(
      () => dstBackup.restoreFromEncryptedBackupBytes(
        backupBytes: backupBytes,
        passphrase: 'SandiSalah999',
      ),
      throwsA(isA<BackupException>()),
    );

    // Modifikasi satu karakter ciphertext wajib ditolak
    final Map<String, dynamic> tamperedEnv =
        jsonDecode(utf8.decode(backupBytes)) as Map<String, dynamic>;
    final Uint8List origCipher =
        base64.decode(tamperedEnv['ciphertext_b64'] as String);
    origCipher[0] ^= 0xFF;
    tamperedEnv['ciphertext_b64'] = base64.encode(origCipher);
    final Uint8List tamperedBytes =
        Uint8List.fromList(utf8.encode(jsonEncode(tamperedEnv)));

    await expectLater(
      () => dstBackup.restoreFromEncryptedBackupBytes(
        backupBytes: tamperedBytes,
        passphrase: 'RT005Aman2026',
      ),
      throwsA(isA<BackupException>()),
    );

    // Restore valid memulihkan seluruh data & audit
    final BackupRestoreResult res =
        await dstBackup.restoreFromEncryptedBackupBytes(
      backupBytes: backupBytes,
      passphrase: 'RT005Aman2026',
    );
    expect(res.restoredTransactions, 1);
    final FinanceSummary sum = await dstFinance.getSummary();
    expect(sum.balanceIdr, 500000);
    expect((await dstAudit.verifyChain()).isValid, isTrue);

    await srcDb.close();
    await dstDb.close();
  });

  test('Snapshot Ed25519 terenkripsi diverifikasi dan menolak pemalsuan tanda tangan', () async {
    final CryptoService crypto = CryptoService();

    // Perangkat Bendahara
    final AppDatabase tDb = await _openInMemDb();
    final RoleGuard tGuard =
        RoleGuard(initialMode: AppRoleMode.treasurer, initialUnlocked: true);
    final AuthService tAuth = AuthService(
      secretStore: _MemStore(),
      cryptoService: crypto,
      pinIterations: 10000,
    );
    final AuditRepository tAudit =
        AuditRepository(database: tDb, cryptoService: crypto);
    final FinanceRepository tFinance = FinanceRepository(
      database: tDb,
      auditRepository: tAudit,
      roleGuard: tGuard,
    );
    final SnapshotService tSnap = SnapshotService(
      database: tDb,
      financeRepository: tFinance,
      auditRepository: tAudit,
      profileRepository: ProfileRepository(database: tDb),
      authService: tAuth,
      cryptoService: crypto,
      roleGuard: tGuard,
      kdfIterations: 10000,
    );

    final List<CategoryItem> cats =
        await tFinance.getCategories(type: TransactionType.income);
    await tFinance.createTransaction(
      type: TransactionType.income,
      categoryId: cats[1].id,
      txDate: '2026-12-15',
      description: 'Sumbangan warga untuk pos ronda',
      amountIdr: 350000,
    );

    final SnapshotExportResult exported =
        await tSnap.exportSignedEncryptedSnapshot(
      sharedPassphrase: 'SnapshotRT005Kuat',
    );

    // Perangkat Pengurus Lain (Baca-Saja)
    final AppDatabase vDb = await _openInMemDb();
    final RoleGuard vGuard =
        RoleGuard(initialMode: AppRoleMode.viewer, initialUnlocked: true);
    final AuthService vAuth = AuthService(
      secretStore: _MemStore(),
      cryptoService: crypto,
      pinIterations: 10000,
    );
    final AuditRepository vAudit =
        AuditRepository(database: vDb, cryptoService: crypto);
    final FinanceRepository vFinance = FinanceRepository(
      database: vDb,
      auditRepository: vAudit,
      roleGuard: vGuard,
    );
    final SnapshotService vSnap = SnapshotService(
      database: vDb,
      financeRepository: vFinance,
      auditRepository: vAudit,
      profileRepository: ProfileRepository(database: vDb),
      authService: vAuth,
      cryptoService: crypto,
      roleGuard: vGuard,
      kdfIterations: 10000,
    );

    // Modifikasi tanda tangan Ed25519 wajib ditolak
    final Map<String, dynamic> badSigEnv =
        jsonDecode(utf8.decode(exported.bytes)) as Map<String, dynamic>;
    final Uint8List sig =
        base64.decode(badSigEnv['signature_ed25519_b64'] as String);
    sig[5] ^= 0x01;
    badSigEnv['signature_ed25519_b64'] = base64.encode(sig);
    await expectLater(
      () => vSnap.verifyAndPreviewSnapshot(
        snapshotBytes: Uint8List.fromList(utf8.encode(jsonEncode(badSigEnv))),
        sharedPassphrase: 'SnapshotRT005Kuat',
      ),
      throwsA(isA<SecurityIntegrityException>()),
    );

    // Impor valid berhasil dipratinjau & diterapkan
    final SnapshotImportPreview preview = await vSnap.verifyAndPreviewSnapshot(
      snapshotBytes: exported.bytes,
      sharedPassphrase: 'SnapshotRT005Kuat',
    );
    expect(preview.isNewPairing, isTrue);
    expect(preview.balanceIdr, 350000);

    await vSnap.applyVerifiedSnapshot(preview);
    final FinanceSummary viewerSummary = await vFinance.getSummary();
    expect(viewerSummary.balanceIdr, 350000);

    // Perangkat Pengurus Lain tetap dilarang menulis
    expect(
      () => vFinance.createTransaction(
        type: TransactionType.income,
        categoryId: cats.first.id,
        txDate: '2026-12-16',
        description: 'Percobaan tulis baca-saja',
        amountIdr: 5000,
      ),
      throwsA(isA<AccessDeniedException>()),
    );

    await tDb.close();
    await vDb.close();
  });
}
