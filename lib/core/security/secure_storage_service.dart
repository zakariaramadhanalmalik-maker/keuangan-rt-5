import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraksi penyimpanan rahasia berbasis Android Keystore.
/// Memungkinkan penggantian implementasi in-memory pada pengujian otomatis.
abstract class KeyValueSecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<void> deleteAll();
}

/// Implementasi produksi menggunakan `flutter_secure_storage` v10
/// (RSA-OAEP-SHA256 + AES-GCM-NoPadding melalui Android Keystore).
class SecureStorageService implements KeyValueSecretStore {
  SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                keyCipherAlgorithm:
                    KeyCipherAlgorithm.RSA_ECB_OAEPwithSHA_256andMGF1Padding,
                storageCipherAlgorithm:
                    StorageCipherAlgorithm.AES_GCM_NoPadding,
                migrateOnAlgorithmChange: true,
                resetOnError: false,
              ),
            );

  final FlutterSecureStorage _storage;

  // Kunci penyimpanan aman
  static const String keyDbEncryptionKey = 'rt005_db_enc_key_v1';
  static const String keyPinHash = 'rt005_pin_hash_v1';
  static const String keyPinSalt = 'rt005_pin_salt_v1';
  static const String keyPinIterations = 'rt005_pin_iterations_v1';
  static const String keyFailedAttempts = 'rt005_failed_attempts_v1';
  static const String keyLockoutUntilMs = 'rt005_lockout_until_ms_v1';
  static const String keyBiometricEnabled = 'rt005_biometric_enabled_v1';
  static const String keyAutoLockSeconds = 'rt005_auto_lock_seconds_v1';
  static const String keyActiveRoleMode = 'rt005_active_role_mode_v1';
  static const String keySetupCompleted = 'rt005_setup_completed_v1';
  static const String keyEd25519PrivateSeed = 'rt005_ed25519_priv_v1';
  static const String keyEd25519PublicKey = 'rt005_ed25519_pub_v1';
  static const String keyPairedTreasurerPubKey = 'rt005_paired_treasurer_pub_v1';

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}
