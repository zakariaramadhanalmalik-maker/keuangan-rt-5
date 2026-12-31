import 'package:flutter_test/flutter_test.dart';
import 'package:keuangan_rt_005_rw_006/core/constants/app_constants.dart';
import 'package:keuangan_rt_005_rw_006/core/errors/app_exceptions.dart';
import 'package:keuangan_rt_005_rw_006/core/security/crypto_service.dart';
import 'package:keuangan_rt_005_rw_006/core/security/role_guard.dart';
import 'package:keuangan_rt_005_rw_006/data/db/app_database.dart';
import 'package:keuangan_rt_005_rw_006/data/db/db_migrations.dart';
import 'package:keuangan_rt_005_rw_006/data/models/category.dart';
import 'package:keuangan_rt_005_rw_006/data/models/finance_summary.dart';
import 'package:keuangan_rt_005_rw_006/data/models/finance_transaction.dart';
import 'package:keuangan_rt_005_rw_006/data/repositories/audit_repository.dart';
import 'package:keuangan_rt_005_rw_006/data/repositories/finance_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase appDb;
  late RoleGuard roleGuard;
  late FinanceRepository financeRepo;
  late AuditRepository auditRepo;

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
    roleGuard = RoleGuard(
      initialMode: AppRoleMode.treasurer,
      initialUnlocked: true,
    );
    auditRepo = AuditRepository(
      database: appDb,
      cryptoService: CryptoService(),
    );
    financeRepo = FinanceRepository(
      database: appDb,
      auditRepository: auditRepo,
      roleGuard: roleGuard,
    );
  });

  tearDown(() async {
    await appDb.close();
  });

  test('Perhitungan saldo otomatis, koreksi jurnal, dan void tanpa hard delete', () async {
    final List<CategoryItem> inCats =
        await financeRepo.getCategories(type: TransactionType.income);
    final List<CategoryItem> outCats =
        await financeRepo.getCategories(type: TransactionType.expense);
    expect(inCats.length, 4);
    expect(outCats.length, 4);

    // Tambah uang masuk Rp 250.000
    final FinanceTransaction txIn = await financeRepo.createTransaction(
      type: TransactionType.income,
      categoryId: inCats.first.id,
      txDate: '2026-12-01',
      description: 'Dana jumputan RT minggu pertama',
      amountIdr: 250000,
    );

    // Tambah uang keluar Rp 75.000
    final FinanceTransaction txOut = await financeRepo.createTransaction(
      type: TransactionType.expense,
      categoryId: outCats.first.id,
      txDate: '2026-12-05',
      description: 'Konsumsi kerja bakti',
      amountIdr: 75000,
    );

    FinanceSummary summary = await financeRepo.getSummary();
    expect(summary.totalIncomeIdr, 250000);
    expect(summary.totalExpenseIdr, 75000);
    expect(summary.balanceIdr, 175000);

    // Koreksi uang masuk dari 250.000 menjadi 300.000 (jurnal pengganti atomik)
    final FinanceTransaction corrected = await financeRepo.correctTransaction(
      originalTxId: txIn.id,
      type: TransactionType.income,
      categoryId: inCats.first.id,
      txDate: '2026-12-01',
      description: 'Dana jumputan RT minggu pertama (dikoreksi)',
      amountIdr: 300000,
      reason: 'Koreksi sesuai catatan nota fisik',
    );
    expect(corrected.replacesTxId, txIn.id);

    summary = await financeRepo.getSummary();
    expect(summary.totalIncomeIdr, 300000);
    expect(summary.balanceIdr, 225000);
    expect(summary.voidedTransactionCount, 1);

    // Void transaksi pengeluaran
    await financeRepo.voidTransaction(
      txId: txOut.id,
      reason: 'Dobel pencatatan oleh bendahara',
    );

    summary = await financeRepo.getSummary();
    expect(summary.totalExpenseIdr, 0);
    expect(summary.balanceIdr, 300000);
    expect(summary.voidedTransactionCount, 2);

    // Hard delete wajib ditolak oleh trigger SQLite
    expect(
      () => appDb.executor.delete(
        'transactions',
        where: 'id = ?',
        whereArgs: <Object?>[txOut.id],
      ),
      throwsA(isA<DatabaseException>()),
    );

    // Rantai audit log tetap valid
    expect((await auditRepo.verifyChain()).isValid, isTrue);
  });

  test('Menolak nominal nol, negatif, dan manipulasi peran mode baca-saja', () async {
    final List<CategoryItem> inCats =
        await financeRepo.getCategories(type: TransactionType.income);

    expect(
      () => financeRepo.createTransaction(
        type: TransactionType.income,
        categoryId: inCats.first.id,
        txDate: '2026-12-01',
        description: 'Uji nominal nol',
        amountIdr: 0,
      ),
      throwsA(isA<ValidationException>()),
    );

    expect(
      () => financeRepo.createTransaction(
        type: TransactionType.income,
        categoryId: inCats.first.id,
        txDate: '2026-12-01',
        description: 'Uji nominal negatif',
        amountIdr: -5000,
      ),
      throwsA(isA<ValidationException>()),
    );

    // Alihkan ke mode Pengurus Lain (Baca-Saja)
    roleGuard.updateSession(mode: AppRoleMode.viewer, unlocked: true);
    expect(
      () => financeRepo.createTransaction(
        type: TransactionType.income,
        categoryId: inCats.first.id,
        txDate: '2026-12-01',
        description: 'Percobaan ubah oleh baca-saja',
        amountIdr: 10000,
      ),
      throwsA(isA<AccessDeniedException>()),
    );
  });
}
