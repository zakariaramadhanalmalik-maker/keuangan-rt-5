/// Hierarki pengecualian terstruktur dengan pesan ramah Bahasa Indonesia.
sealed class AppException implements Exception {
  const AppException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ValidationException extends AppException {
  const ValidationException(super.message);
}

class AccessDeniedException extends AppException {
  const AccessDeniedException(super.message);
}

class AuthenticationException extends AppException {
  const AuthenticationException(super.message);
}

class AccountLockedException extends AppException {
  const AccountLockedException(super.message, {required this.lockedUntil});
  final DateTime lockedUntil;
}

class SecurityIntegrityException extends AppException {
  const SecurityIntegrityException(super.message);
}

class BackupException extends AppException {
  const BackupException(super.message);
}

class DatabaseOperationException extends AppException {
  const DatabaseOperationException(super.message);
}
