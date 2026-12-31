import 'package:sqflite_common/sqlite_api.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_wib_formatter.dart';

/// Sistem migrasi skema SQLite terversi agar pembaruan APK ke versi berikutnya
/// tetap mempertahankan seluruh catatan kas RT tanpa kehilangan data.
class DbMigrations {
  DbMigrations._();

  static const int latestVersion = AppConstants.currentDbSchemaVersion;

  static Future<void> runCreate(Database db, int version) async {
    await db.execute('PRAGMA foreign_keys = ON');
    for (int v = 1; v <= version; v++) {
      await _applyVersion(db, v);
    }
  }

  static Future<void> runUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    await db.execute('PRAGMA foreign_keys = ON');
    for (int v = oldVersion + 1; v <= newVersion; v++) {
      await _applyVersion(db, v);
    }
  }

  static Future<void> _applyVersion(Database db, int version) async {
    switch (version) {
      case 1:
        await _migrateToV1(db);
        break;
      default:
        throw StateError('Versi migrasi database tidak didukung: $version');
    }
  }

  static Future<void> _migrateToV1(Database db) async {
    final int nowMs = DateWibFormatter.nowEpochMs();

    // 1. Metadata migrasi
    await db.execute('''
      CREATE TABLE IF NOT EXISTS schema_migrations (
        version INTEGER PRIMARY KEY,
        applied_at_ms INTEGER NOT NULL,
        description TEXT NOT NULL
      )
    ''');

    // 2. Profil RT dan mode peran perangkat lokal
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_profile (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        mode TEXT NOT NULL CHECK (mode IN ('TREASURER', 'VIEWER')),
        device_label TEXT NOT NULL,
        rt_label TEXT NOT NULL,
        rw_label TEXT NOT NULL,
        dukuh_label TEXT NOT NULL,
        desa_label TEXT NOT NULL,
        treasurer_public_key_b64 TEXT,
        last_snapshot_seq INTEGER NOT NULL DEFAULT 0,
        updated_at_ms INTEGER NOT NULL
      )
    ''');

    // 3. Kategori Uang Masuk & Uang Keluar (dinormalisasi)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL CHECK (type IN ('IN', 'OUT')),
        name TEXT NOT NULL,
        is_default INTEGER NOT NULL DEFAULT 1 CHECK (is_default IN (0, 1)),
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
        UNIQUE (type, name)
      )
    ''');

    // 4. Buku Besar Transaksi (Nominal INTEGER 64-bit Rupiah penuh, larangan hard delete)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS transactions (
        id TEXT PRIMARY KEY,
        tx_type TEXT NOT NULL CHECK (tx_type IN ('IN', 'OUT')),
        category_id INTEGER NOT NULL,
        tx_date TEXT NOT NULL,
        tx_datetime_wib TEXT NOT NULL,
        description TEXT NOT NULL,
        amount_idr INTEGER NOT NULL CHECK (amount_idr > 0),
        status TEXT NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'VOIDED')),
        replaces_tx_id TEXT,
        void_reason TEXT,
        created_at_ms INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL,
        created_by_role TEXT NOT NULL,
        FOREIGN KEY (category_id) REFERENCES categories(id) ON UPDATE CASCADE ON DELETE RESTRICT,
        FOREIGN KEY (replaces_tx_id) REFERENCES transactions(id) ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_date ON transactions(tx_date DESC, created_at_ms DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_type_status ON transactions(tx_type, status)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_category ON transactions(category_id)',
    );

    // 5. Trigger pencegah hard delete pada buku besar keuangan
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_transactions_no_delete
      BEFORE DELETE ON transactions
      BEGIN
        SELECT RAISE(ABORT, 'Hard delete transaksi keuangan dilarang. Gunakan pembatalan/void.');
      END;
    ''');

    // 6. Log Audit append-only dengan rantai hash SHA-256
    await db.execute('''
      CREATE TABLE IF NOT EXISTS audit_log (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        id TEXT NOT NULL UNIQUE,
        timestamp_ms INTEGER NOT NULL,
        timestamp_wib TEXT NOT NULL,
        action TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        actor_role TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        prev_hash TEXT NOT NULL,
        entry_hash TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_audit_entity ON audit_log(entity_type, entity_id)',
    );

    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_audit_no_update
      BEFORE UPDATE ON audit_log
      BEGIN
        SELECT RAISE(ABORT, 'audit_log bersifat append-only dan tidak boleh diubah.');
      END;
    ''');

    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_audit_no_delete
      BEFORE DELETE ON audit_log
      BEGIN
        SELECT RAISE(ABORT, 'audit_log bersifat append-only dan tidak boleh dihapus.');
      END;
    ''');

    // 7. Riwayat impor snapshot dari Bendahara
    await db.execute('''
      CREATE TABLE IF NOT EXISTS snapshot_imports (
        id TEXT PRIMARY KEY,
        snapshot_seq INTEGER NOT NULL UNIQUE,
        exported_at_wib TEXT NOT NULL,
        signer_public_key_b64 TEXT NOT NULL,
        payload_sha256 TEXT NOT NULL,
        tx_count INTEGER NOT NULL,
        balance_idr INTEGER NOT NULL,
        imported_at_ms INTEGER NOT NULL
      )
    ''');

    // Seed profil awal RT 005 / RW 006
    await db.insert(
      'app_profile',
      <String, Object?>{
        'id': 1,
        'mode': AppRoleMode.treasurer.code,
        'device_label': 'Perangkat Utama',
        'rt_label': 'RT. 005',
        'rw_label': 'RW. 006',
        'dukuh_label': 'Dukuh Tendoksari',
        'desa_label': 'Desa Tahunan',
        'treasurer_public_key_b64': null,
        'last_snapshot_seq': 0,
        'updated_at_ms': nowMs,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );

    // Seed kategori Uang Masuk bawaan sesuai dokumen spesifikasi
    for (int i = 0; i < AppConstants.defaultIncomeCategories.length; i++) {
      await db.insert(
        'categories',
        <String, Object?>{
          'type': TransactionType.income.code,
          'name': AppConstants.defaultIncomeCategories[i],
          'is_default': 1,
          'sort_order': i + 1,
          'is_active': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    // Seed kategori Uang Keluar bawaan sesuai dokumen spesifikasi
    for (int i = 0; i < AppConstants.defaultExpenseCategories.length; i++) {
      await db.insert(
        'categories',
        <String, Object?>{
          'type': TransactionType.expense.code,
          'name': AppConstants.defaultExpenseCategories[i],
          'is_default': 1,
          'sort_order': i + 1,
          'is_active': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    await db.insert(
      'schema_migrations',
      <String, Object?>{
        'version': 1,
        'applied_at_ms': nowMs,
        'description':
            'Skema awal RT 005 / RW 006: profil, kategori, transaksi atomik tanpa hard-delete, audit_log rantai hash SHA-256, dan snapshot_imports.',
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }
}
