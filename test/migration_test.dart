import 'package:flutter_test/flutter_test.dart';
import 'package:keuangan_rt_005_rw_006/core/constants/app_constants.dart';
import 'package:keuangan_rt_005_rw_006/core/security/crypto_service.dart';
import 'package:keuangan_rt_005_rw_006/core/security/role_guard.dart';
import 'package:keuangan_rt_005_rw_006/data/db/app_database.dart';
import 'package:keuangan_rt_005_rw_006/data/db/db_migrations.dart';
import 'package:keuangan_rt_005_rw_006/data/models/category.dart';
import 'package:keuangan_rt_005_rw_006/data/repositories/audit_repository.dart';
import 'package:keuangan_rt_005_rw_006/data/repositories/finance_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('Migrasi idempoten menjaga seluruh transaksi dan kategori bawaan', () async {
    final Database rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: DbMigrations.latestVersion,
        onConfigure: (Database db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: DbMigrations.runCreate,
      ),
    );
    final AppDatabase appDb = AppDatabase.fromExisting(rawDb);
    final FinanceRepository financeRepo = FinanceRepository(
      database: appDb,
      auditRepository: AuditRepository(
        database: appDb,
        cryptoService: CryptoService(),
      ),
      roleGuard: RoleGuard(
        initialMode: AppRoleMode.treasurer,
        initialUnlocked: true,
      ),
    );

    final List<CategoryItem> categories = await financeRepo.getCategories();
    expect(categories.length, 8);
    expect(await appDb.getSchemaVersion(), DbMigrations.latestVersion);

    await financeRepo.createTransaction(
      type: TransactionType.income,
      categoryId: categories.first.id,
      txDate: '2026-12-20',
      description: 'Transaksi uji migrasi',
      amountIdr: 125000,
    );

    // Jalankan upgrade ulang (simulasi pembaruan APK tanpa kehilangan data)
    await DbMigrations.runUpgrade(rawDb, 1, DbMigrations.latestVersion);
    expect((await financeRepo.getSummary()).balanceIdr, 125000);

    await appDb.close();
  });
}
