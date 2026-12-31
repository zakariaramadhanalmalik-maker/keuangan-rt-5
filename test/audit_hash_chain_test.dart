import 'package:flutter_test/flutter_test.dart';
import 'package:keuangan_rt_005_rw_006/core/constants/app_constants.dart';
import 'package:keuangan_rt_005_rw_006/core/security/crypto_service.dart';
import 'package:keuangan_rt_005_rw_006/core/security/role_guard.dart';
import 'package:keuangan_rt_005_rw_006/data/db/app_database.dart';
import 'package:keuangan_rt_005_rw_006/data/db/db_migrations.dart';
import 'package:keuangan_rt_005_rw_006/data/models/audit_log_entry.dart';
import 'package:keuangan_rt_005_rw_006/data/models/category.dart';
import 'package:keuangan_rt_005_rw_006/data/repositories/audit_repository.dart';
import 'package:keuangan_rt_005_rw_006/data/repositories/finance_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase appDb;
  late AuditRepository auditRepo;
  late FinanceRepository financeRepo;

  setUp(() async {
    final Database rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: DbMigrations.latestVersion,
        onConfigure: (Database db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: DbMigrations.runCreate,
      ),
    );
    appDb = AppDatabase.fromExisting(rawDb);
    auditRepo = AuditRepository(
      database: appDb,
      cryptoService: CryptoService(),
    );
    financeRepo = FinanceRepository(
      database: appDb,
      auditRepository: auditRepo,
      roleGuard: RoleGuard(
        initialMode: AppRoleMode.treasurer,
        initialUnlocked: true,
      ),
    );
  });

  tearDown(() async {
    await appDb.close();
  });

  test('Trigger append-only memblokir UPDATE/DELETE dan deteksi kerusakan rantai hash', () async {
    final List<CategoryItem> inCats =
        await financeRepo.getCategories(type: TransactionType.income);

    await financeRepo.createTransaction(
      type: TransactionType.income,
      categoryId: inCats.first.id,
      txDate: '2026-12-01',
      description: 'Transaksi pertama',
      amountIdr: 100000,
    );
    await financeRepo.createTransaction(
      type: TransactionType.income,
      categoryId: inCats.first.id,
      txDate: '2026-12-02',
      description: 'Transaksi kedua',
      amountIdr: 150000,
    );

    final AuditChainVerificationResult ok = await auditRepo.verifyChain();
    expect(ok.isValid, isTrue);
    expect(ok.checkedCount, 2);

    // Trigger SQLite menolak modifikasi langsung
    expect(
      () => appDb.executor.update(
        'audit_log',
        <String, Object?>{'payload_json': '{}'},
        where: 'seq = ?',
        whereArgs: <Object?>[1],
      ),
      throwsA(isA<DatabaseException>()),
    );

    // Simulasikan manipulasi isi log di luar aplikasi (mis. dari file backup yang diubah)
    final List<AuditLogEntry> entries = await auditRepo.listAll();
    final List<AuditLogEntry> tampered = <AuditLogEntry>[
      AuditLogEntry(
        seq: entries[0].seq,
        id: entries[0].id,
        timestampMs: entries[0].timestampMs,
        timestampWib: entries[0].timestampWib,
        action: entries[0].action,
        entityType: entries[0].entityType,
        entityId: entries[0].entityId,
        actorRole: entries[0].actorRole,
        payloadJson: '{"amount_idr":99999999}',
        prevHash: entries[0].prevHash,
        entryHash: entries[0].entryHash,
      ),
      entries[1],
    ];

    final AuditChainVerificationResult failed =
        await auditRepo.verifyEntriesList(tampered);
    expect(failed.isValid, isFalse);
    expect(failed.brokenAtSeq, 1);
  });
}
