import 'dart:convert';
import 'dart:typed_data';

import '../constants/app_constants.dart';
import '../errors/app_exceptions.dart';
import '../utils/input_validators.dart';
import 'crypto_service.dart';
import 'secure_storage_service.dart';

/// Status autentikasi & penguncian yang tersimpan persisten.
class LockoutStatus {
  const LockoutStatus({
    required this.failedAttempts,
    this.lockedUntil,
  });

  final int failedAttempts;
  final DateTime? lockedUntil;

  bool get isLocked =>
      lockedUntil != null && lockedUntil!.isAfter(DateTime.now().toUtc());

  Duration get remainingLockDuration {
    if (lockedUntil == null) {
      return Duration.zero;
    }
    final Duration diff = lockedUntil!.difference(DateTime.now().toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }
}

/// Layanan autentikasi lokal dengan PBKDF2-HMAC-SHA256, perbandingan
/// waktu-konstan, dan penguncian progresif persisten di Android Keystore.
class AuthService {
  AuthService({
    required KeyValueSecretStore secretStore,
    required CryptoService cryptoService,
    this.pinIterations = AppConstants.pinPbkdf2Iterations,
    DateTime Function()? clockUtc,
  })  : _store = secretStore,
        _crypto = cryptoService,
        _clockUtc = clockUtc ?? (() => DateTime.now().toUtc());

  final KeyValueSecretStore _store;
  final CryptoService _crypto;
  final int pinIterations;
  final DateTime Function() _clockUtc;

  static const int maxAttemptsBeforeLock = 5;

  /// Mengambil atau membangkitkan kunci enkripsi database SQLCipher 256-bit.
  Future<String> getOrCreateDatabaseKey() async {
    final String? existing =
        await _store.read(SecureStorageService.keyDbEncryptionKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final String generated = _crypto.generateDatabaseKeyBase64();
    await _store.write(SecureStorageService.keyDbEncryptionKey, generated);
    return generated;
  }

  Future<bool> isSetupCompleted() async {
    final String? flag =
        await _store.read(SecureStorageService.keySetupCompleted);
    final String? hash = await _store.read(SecureStorageService.keyPinHash);
    return flag == 'true' && hash != null && hash.isNotEmpty;
  }

  Future<AppRoleMode> getStoredRoleMode() async {
    final String? raw =
        await _store.read(SecureStorageService.keyActiveRoleMode);
    if (raw == null || raw.isEmpty) {
      return AppRoleMode.viewer;
    }
    return AppRoleMode.fromCode(raw);
  }

  Future<void> setStoredRoleMode(AppRoleMode mode) async {
    await _store.write(SecureStorageService.keyActiveRoleMode, mode.code);
  }

  Future<bool> isBiometricEnabled() async {
    return (await _store.read(SecureStorageService.keyBiometricEnabled)) ==
        'true';
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await _store.write(
      SecureStorageService.keyBiometricEnabled,
      enabled ? 'true' : 'false',
    );
  }

  Future<int> getAutoLockSeconds() async {
    final String? raw =
        await _store.read(SecureStorageService.keyAutoLockSeconds);
    final int? parsed = raw == null ? null : int.tryParse(raw);
    if (parsed == null ||
        !AppConstants.autoLockOptionsSeconds.contains(parsed)) {
      return AppConstants.defaultAutoLockSeconds;
    }
    return parsed;
  }

  Future<void> setAutoLockSeconds(int seconds) async {
    if (!AppConstants.autoLockOptionsSeconds.contains(seconds)) {
      throw const ValidationException('Pilihan waktu kunci otomatis tidak valid.');
    }
    await _store.write(
      SecureStorageService.keyAutoLockSeconds,
      seconds.toString(),
    );
  }

  /// Menyimpan verifikator PIN baru menggunakan salt acak 32-byte unik.
  Future<void> configurePin(String rawPin, {required AppRoleMode roleMode}) async {
    final String validPin = InputValidators.validatePin(rawPin);
    await _savePinVerifier(validPin);
    await _store.write(SecureStorageService.keyActiveRoleMode, roleMode.code);
    await _store.write(SecureStorageService.keySetupCompleted, 'true');
    await _resetLockoutCounters();
  }

  /// Mengganti PIN lama setelah memverifikasi PIN saat ini.
  Future<void> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    final bool verified = await verifyPin(currentPin);
    if (!verified) {
      throw const AuthenticationException('PIN lama tidak sesuai.');
    }
    final String validNewPin = InputValidators.validatePin(newPin);
    if (validNewPin == currentPin.trim()) {
      throw const ValidationException(
        'PIN baru tidak boleh sama dengan PIN sebelumnya.',
      );
    }
    await _savePinVerifier(validNewPin);
    await _resetLockoutCounters();
  }

  Future<void> _savePinVerifier(String pin) async {
    final Uint8List salt = _crypto.randomBytes(AppConstants.kdfSaltLengthBytes);
    final Uint8List hash = await _crypto.deriveKeyBytesPbkdf2(
      secret: pin,
      salt: salt,
      iterations: pinIterations,
    );
    await _store.write(SecureStorageService.keyPinSalt, base64.encode(salt));
    await _store.write(SecureStorageService.keyPinHash, base64.encode(hash));
    await _store.write(
      SecureStorageService.keyPinIterations,
      pinIterations.toString(),
    );
  }

  Future<LockoutStatus> getLockoutStatus() async {
    final int attempts = int.tryParse(
          await _store.read(SecureStorageService.keyFailedAttempts) ?? '0',
        ) ??
        0;
    final int lockedUntilMs = int.tryParse(
          await _store.read(SecureStorageService.keyLockoutUntilMs) ?? '0',
        ) ??
        0;
    final DateTime now = _clockUtc();
    DateTime? lockedUntil;
    if (lockedUntilMs > 0) {
      final DateTime candidate =
          DateTime.fromMillisecondsSinceEpoch(lockedUntilMs, isUtc: true);
      if (candidate.isAfter(now)) {
        lockedUntil = candidate;
      }
    }
    return LockoutStatus(failedAttempts: attempts, lockedUntil: lockedUntil);
  }

  /// Memverifikasi PIN pengguna dengan penundaan progresif & penguncian persisten.
  /// Melempar [AccountLockedException] bila masih terkunci.
  Future<bool> verifyPin(String rawPin) async {
    final LockoutStatus status = await getLockoutStatus();
    if (status.lockedUntil != null && status.lockedUntil!.isAfter(_clockUtc())) {
      final int remainingSec =
          status.lockedUntil!.difference(_clockUtc()).inSeconds.clamp(1, 3600);
      throw AccountLockedException(
        'Terlalu banyak percobaan salah. Coba lagi dalam $remainingSec detik.',
        lockedUntil: status.lockedUntil!,
      );
    }

    final String trimmed = rawPin.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      throw const ValidationException('Masukkan 6 digit angka PIN.');
    }

    final String? saltB64 = await _store.read(SecureStorageService.keyPinSalt);
    final String? hashB64 = await _store.read(SecureStorageService.keyPinHash);
    final int storedIterations = int.tryParse(
          await _store.read(SecureStorageService.keyPinIterations) ?? '',
        ) ??
        pinIterations;

    if (saltB64 == null || hashB64 == null) {
      throw const AuthenticationException(
        'PIN lokal belum dikonfigurasi pada perangkat ini.',
      );
    }

    final Uint8List salt = Uint8List.fromList(base64.decode(saltB64));
    final Uint8List expectedHash = Uint8List.fromList(base64.decode(hashB64));
    final Uint8List actualHash = await _crypto.deriveKeyBytesPbkdf2(
      secret: trimmed,
      salt: salt,
      iterations: storedIterations,
    );

    if (_crypto.constantTimeEquals(actualHash, expectedHash)) {
      await _resetLockoutCounters();
      return true;
    }

    // Catat kegagalan secara persisten
    final int nextAttempts = status.failedAttempts + 1;
    await _store.write(
      SecureStorageService.keyFailedAttempts,
      nextAttempts.toString(),
    );

    final Duration lockDuration = _lockDurationForAttempts(nextAttempts);
    if (lockDuration > Duration.zero) {
      final DateTime lockedUntil = _clockUtc().add(lockDuration);
      await _store.write(
        SecureStorageService.keyLockoutUntilMs,
        lockedUntil.millisecondsSinceEpoch.toString(),
      );
      throw AccountLockedException(
        'PIN salah $nextAttempts kali. Aplikasi dikunci selama ${_formatDurationId(lockDuration)}.',
        lockedUntil: lockedUntil,
      );
    }

    return false;
  }

  /// Mendapatkan/membuat pasangan kunci Ed25519 perangkat Bendahara.
  Future<Ed25519KeyMaterial> getOrCreateTreasurerSigningKeys() async {
    final String? priv =
        await _store.read(SecureStorageService.keyEd25519PrivateSeed);
    final String? pub =
        await _store.read(SecureStorageService.keyEd25519PublicKey);
    if (priv != null && priv.isNotEmpty && pub != null && pub.isNotEmpty) {
      final String fp = await _crypto.computePublicKeyFingerprintFromBase64(pub);
      return Ed25519KeyMaterial(
        privateSeedBase64: priv,
        publicKeyBase64: pub,
        fingerprint: fp,
      );
    }
    final Ed25519KeyMaterial created = await _crypto.generateEd25519KeyPair();
    await _store.write(
      SecureStorageService.keyEd25519PrivateSeed,
      created.privateSeedBase64,
    );
    await _store.write(
      SecureStorageService.keyEd25519PublicKey,
      created.publicKeyBase64,
    );
    return created;
  }

  Future<String?> getPairedTreasurerPublicKey() {
    return _store.read(SecureStorageService.keyPairedTreasurerPubKey);
  }

  Future<void> setPairedTreasurerPublicKey(String publicKeyBase64) async {
    await _store.write(
      SecureStorageService.keyPairedTreasurerPubKey,
      publicKeyBase64,
    );
  }

  Future<void> clearPairedTreasurerPublicKey() async {
    await _store.delete(SecureStorageService.keyPairedTreasurerPubKey);
  }

  Future<void> _resetLockoutCounters() async {
    await _store.write(SecureStorageService.keyFailedAttempts, '0');
    await _store.write(SecureStorageService.keyLockoutUntilMs, '0');
  }

  Duration _lockDurationForAttempts(int attempts) {
    if (attempts < maxAttemptsBeforeLock) {
      return Duration.zero;
    }
    if (attempts == 5) {
      return const Duration(seconds: 30);
    }
    if (attempts == 6) {
      return const Duration(minutes: 1);
    }
    if (attempts == 7) {
      return const Duration(minutes: 5);
    }
    if (attempts == 8) {
      return const Duration(minutes: 15);
    }
    return const Duration(minutes: 30);
  }

  String _formatDurationId(Duration d) {
    if (d.inMinutes >= 1) {
      return '${d.inMinutes} menit';
    }
    return '${d.inSeconds} detik';
  }
}
