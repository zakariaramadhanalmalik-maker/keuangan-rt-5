import '../constants/app_constants.dart';
import '../errors/app_exceptions.dart';

/// Penjaga akses peran lokal & status kunci sesi di lapisan service/repository.
/// Verifikasi keamanan TIDAK pernah bergantung pada penyembunyian tombol UI.
class RoleGuard {
  RoleGuard({
    AppRoleMode initialMode = AppRoleMode.viewer,
    bool initialUnlocked = false,
  })  : _currentMode = initialMode,
        _isUnlocked = initialUnlocked;

  AppRoleMode _currentMode;
  bool _isUnlocked;

  AppRoleMode get currentMode => _currentMode;
  bool get isUnlocked => _isUnlocked;

  void updateSession({
    AppRoleMode? mode,
    bool? unlocked,
  }) {
    if (mode != null) {
      _currentMode = mode;
    }
    if (unlocked != null) {
      _isUnlocked = unlocked;
    }
  }

  void lock() {
    _isUnlocked = false;
  }

  void requireUnlocked() {
    if (!_isUnlocked) {
      throw const AccessDeniedException(
        'Sesi terkunci. Silakan masukkan PIN atau biometrik terlebih dahulu.',
      );
    }
  }

  void requireTreasurerWrite() {
    requireUnlocked();
    if (!_currentMode.canWrite) {
      throw const AccessDeniedException(
        'Mode Baca-Saja aktif. Hanya Bendahara yang dapat mencatat, mengoreksi, atau membatalkan transaksi.',
      );
    }
  }
}
