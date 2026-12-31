import 'package:sqflite_common/sqlite_api.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_wib_formatter.dart';
import '../db/app_database.dart';
import '../models/app_profile.dart';
import '../models/snapshot_metadata.dart';

class ProfileRepository {
  ProfileRepository({required AppDatabase database}) : _appDb = database;

  final AppDatabase _appDb;

  Future<AppProfile> getProfile() async {
    final Database db = _appDb.executor;
    final List<Map<String, Object?>> rows = await db.query(
      'app_profile',
      where: 'id = ?',
      whereArgs: <Object?>[1],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Profil RT tidak ditemukan di database lokal.');
    }
    return AppProfile.fromMap(rows.first);
  }

  Future<void> updateModeAndLabel({
    required AppRoleMode mode,
    String? deviceLabel,
  }) async {
    final Database db = _appDb.executor;
    final Map<String, Object?> updates = <String, Object?>{
      'mode': mode.code,
      'updated_at_ms': DateWibFormatter.nowEpochMs(),
    };
    if (deviceLabel != null && deviceLabel.trim().isNotEmpty) {
      updates['device_label'] = deviceLabel.trim();
    }
    await db.update(
      'app_profile',
      updates,
      where: 'id = ?',
      whereArgs: <Object?>[1],
    );
  }

  Future<void> updateTreasurerPublicKey(String? publicKeyB64) async {
    final Database db = _appDb.executor;
    await db.update(
      'app_profile',
      <String, Object?>{
        'treasurer_public_key_b64': publicKeyB64,
        'updated_at_ms': DateWibFormatter.nowEpochMs(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[1],
    );
  }

  Future<int> getLastSnapshotSeq() async {
    final AppProfile profile = await getProfile();
    return profile.lastSnapshotSeq;
  }

  Future<List<SnapshotImportRecord>> listSnapshotImports({int limit = 20}) async {
    final Database db = _appDb.executor;
    final List<Map<String, Object?>> rows = await db.query(
      'snapshot_imports',
      orderBy: 'snapshot_seq DESC',
      limit: limit,
    );
    return rows.map(SnapshotImportRecord.fromMap).toList();
  }
}
