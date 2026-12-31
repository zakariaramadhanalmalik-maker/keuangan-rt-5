import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';

/// Layanan pembukaan kunci biometrik Android menggunakan BiometricPrompt.
class BiometricService {
  BiometricService({LocalAuthentication? localAuth})
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  Future<bool> isBiometricAvailable() async {
    try {
      final bool canCheck = await _localAuth.canCheckBiometrics;
      final bool supported = await _localAuth.isDeviceSupported();
      if (!canCheck || !supported) {
        return false;
      }
      final List<BiometricType> biometrics =
          await _localAuth.getAvailableBiometrics();
      return biometrics.isNotEmpty;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> authenticate({
    String reason = 'Verifikasi identitas untuk membuka Keuangan RT',
  }) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        authMessages: const <AuthMessages>[
          AndroidAuthMessages(
            signInTitle: 'Autentikasi Keuangan RT',
            biometricHint: 'Sentuh sensor sidik jari atau gunakan wajah',
            biometricNotRecognized: 'Biometrik tidak dikenali. Coba lagi.',
            biometricSuccess: 'Berhasil diverifikasi',
            cancelButton: 'Gunakan PIN',
            deviceCredentialsRequiredTitle: 'Kunci layar perangkat diperlukan',
            deviceCredentialsSetupDescription:
                'Aktifkan kunci layar atau biometrik di pengaturan Android.',
          ),
        ],
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          sensitiveTransaction: true,
        ),
      );
    } on PlatformException {
      return false;
    }
  }
}
