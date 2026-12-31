import '../../core/constants/app_constants.dart';

class AppProfile {
  const AppProfile({
    required this.id,
    required this.mode,
    required this.deviceLabel,
    required this.rtLabel,
    required this.rwLabel,
    required this.dukuhLabel,
    required this.desaLabel,
    required this.lastSnapshotSeq,
    required this.updatedAtMs,
    this.treasurerPublicKeyB64,
  });

  final int id;
  final AppRoleMode mode;
  final String deviceLabel;
  final String rtLabel;
  final String rwLabel;
  final String dukuhLabel;
  final String desaLabel;
  final String? treasurerPublicKeyB64;
  final int lastSnapshotSeq;
  final int updatedAtMs;

  factory AppProfile.fromMap(Map<String, Object?> map) {
    return AppProfile(
      id: map['id']! as int,
      mode: AppRoleMode.fromCode(map['mode']! as String),
      deviceLabel: map['device_label']! as String,
      rtLabel: map['rt_label']! as String,
      rwLabel: map['rw_label']! as String,
      dukuhLabel: map['dukuh_label']! as String,
      desaLabel: map['desa_label']! as String,
      treasurerPublicKeyB64: map['treasurer_public_key_b64'] as String?,
      lastSnapshotSeq: map['last_snapshot_seq']! as int,
      updatedAtMs: map['updated_at_ms']! as int,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'mode': mode.code,
        'device_label': deviceLabel,
        'rt_label': rtLabel,
        'rw_label': rwLabel,
        'dukuh_label': dukuhLabel,
        'desa_label': desaLabel,
        'treasurer_public_key_b64': treasurerPublicKeyB64,
        'last_snapshot_seq': lastSnapshotSeq,
        'updated_at_ms': updatedAtMs,
      };
}
