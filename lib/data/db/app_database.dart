import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;

import '../../core/constants/app_constants.dart';
import 'db_migrations.dart';

/// Pengelola koneksi database SQLCipher terenkripsi AES-256.
class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;

  Database get executor => _db;

  /// Membuka database produksi terenkripsi SQLCipher menggunakan kunci 256-bit
  /// yang diambil dari Android Keystore.
  static Future<AppDatabase> openEncrypted({
    required String password,
    String fileName = AppConstants.databaseFileName,
  }) async {
    final String databasesPath = await sqlcipher.getDatabasesPath();
    final String fullPath = p.join(databasesPath, fileName);

    final Database db = await sqlcipher.openDatabase(
      fullPath,
      password: password,
      version: DbMigrations.latestVersion,
      onConfigure: (Database database) async {
        await database.execute('PRAGMA foreign_keys = ON');
        await database.execute('PRAGMA busy_timeout = 5000');
      },
      onCreate: (Database database, int version) async {
        await DbMigrations.runCreate(database, version);
      },
      onUpgrade: (Database database, int oldVersion, int newVersion) async {
        await DbMigrations.runUpgrade(database, oldVersion, newVersion);
      },
    );
    return AppDatabase._(db);
  }

  /// Membungkus instance [Database] (digunakan pada pengujian unit/integrasi
  /// dengan `sqflite_common_ffi`).
  factory AppDatabase.fromExisting(Database db) => AppDatabase._(db);

  Future<int> getSchemaVersion() async {
    final List<Map<String, Object?>> rows = await _db.rawQuery(
      'SELECT MAX(version) AS max_ver FROM schema_migrations',
    );
    final Object? value = rows.isEmpty ? null : rows.first['max_ver'];
    if (value is int) {
      return value;
    }
    return 0;
  }

  Future<void> close() async {
    await _db.close();
  }
}
