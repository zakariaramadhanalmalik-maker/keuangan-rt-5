import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';
import '../core/security/auth_service.dart';
import '../core/security/biometric_service.dart';
import '../core/security/crypto_service.dart';
import '../core/security/role_guard.dart';
import '../core/security/screen_security_service.dart';
import '../core/security/secure_storage_service.dart';
import '../data/db/app_database.dart';
import '../data/models/app_profile.dart';
import '../data/models/audit_log_entry.dart';
import '../data/models/category.dart';
import '../data/models/finance_summary.dart';
import '../data/models/finance_transaction.dart';
import '../data/models/snapshot_metadata.dart';
import '../data/repositories/audit_repository.dart';
import '../data/repositories/finance_repository.dart';
import '../data/repositories/profile_repository.dart';
import '../services/backup_service.dart';
import '../services/report_export_service.dart';
import '../services/snapshot_service.dart';

// --- Core & Security singletons ---
final Provider<CryptoService> cryptoServiceProvider = Provider<CryptoService>(
  (Ref ref) => CryptoService(),
);

final Provider<KeyValueSecretStore> secretStoreProvider =
    Provider<KeyValueSecretStore>((Ref ref) => SecureStorageService());

final Provider<AuthService> authServiceProvider = Provider<AuthService>(
  (Ref ref) => AuthService(
    secretStore: ref.watch(secretStoreProvider),
    cryptoService: ref.watch(cryptoServiceProvider),
  ),
);

final Provider<BiometricService> biometricServiceProvider =
    Provider<BiometricService>((Ref ref) => BiometricService());

final Provider<ScreenSecurityService> screenSecurityServiceProvider =
    Provider<ScreenSecurityService>((Ref ref) => ScreenSecurityService());

final Provider<RoleGuard> roleGuardProvider = Provider<RoleGuard>(
  (Ref ref) => RoleGuard(),
);

final Provider<ReportExportService> reportExportServiceProvider =
    Provider<ReportExportService>((Ref ref) => const ReportExportService());

// --- Database (diinisialisasi setelah setup / saat aplikasi siap) ---
final FutureProvider<AppDatabase> appDatabaseProvider =
    FutureProvider<AppDatabase>((Ref ref) async {
  final AuthService auth = ref.watch(authServiceProvider);
  final String dbKey = await auth.getOrCreateDatabaseKey();
  final AppDatabase db = await AppDatabase.openEncrypted(password: dbKey);
  ref.onDispose(() {
    db.close();
  });
  return db;
});

// --- Repositories & Services ---
final FutureProvider<AuditRepository> auditRepositoryProvider =
    FutureProvider<AuditRepository>((Ref ref) async {
  final AppDatabase db = await ref.watch(appDatabaseProvider.future);
  return AuditRepository(
    database: db,
    cryptoService: ref.watch(cryptoServiceProvider),
  );
});

final FutureProvider<ProfileRepository> profileRepositoryProvider =
    FutureProvider<ProfileRepository>((Ref ref) async {
  final AppDatabase db = await ref.watch(appDatabaseProvider.future);
  return ProfileRepository(database: db);
});

final FutureProvider<FinanceRepository> financeRepositoryProvider =
    FutureProvider<FinanceRepository>((Ref ref) async {
  final AppDatabase db = await ref.watch(appDatabaseProvider.future);
  final AuditRepository audit = await ref.watch(auditRepositoryProvider.future);
  return FinanceRepository(
    database: db,
    auditRepository: audit,
    roleGuard: ref.watch(roleGuardProvider),
  );
});

final FutureProvider<BackupService> backupServiceProvider =
    FutureProvider<BackupService>((Ref ref) async {
  final AppDatabase db = await ref.watch(appDatabaseProvider.future);
  final AuditRepository audit = await ref.watch(auditRepositoryProvider.future);
  return BackupService(
    database: db,
    auditRepository: audit,
    cryptoService: ref.watch(cryptoServiceProvider),
    roleGuard: ref.watch(roleGuardProvider),
  );
});

final FutureProvider<SnapshotService> snapshotServiceProvider =
    FutureProvider<SnapshotService>((Ref ref) async {
  final AppDatabase db = await ref.watch(appDatabaseProvider.future);
  final FinanceRepository finance =
      await ref.watch(financeRepositoryProvider.future);
  final AuditRepository audit = await ref.watch(auditRepositoryProvider.future);
  final ProfileRepository profile =
      await ref.watch(profileRepositoryProvider.future);
  return SnapshotService(
    database: db,
    financeRepository: finance,
    auditRepository: audit,
    profileRepository: profile,
    authService: ref.watch(authServiceProvider),
    cryptoService: ref.watch(cryptoServiceProvider),
    roleGuard: ref.watch(roleGuardProvider),
  );
});

// --- Session & Auth State ---
enum AppAuthStage { loading, needsSetup, locked, unlocked }

class SessionState {
  const SessionState({
    required this.stage,
    required this.roleMode,
    required this.biometricEnabled,
    required this.autoLockSeconds,
  });

  final AppAuthStage stage;
  final AppRoleMode roleMode;
  final bool biometricEnabled;
  final int autoLockSeconds;

  SessionState copyWith({
    AppAuthStage? stage,
    AppRoleMode? roleMode,
    bool? biometricEnabled,
    int? autoLockSeconds,
  }) {
    return SessionState(
      stage: stage ?? this.stage,
      roleMode: roleMode ?? this.roleMode,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
    );
  }
}

class SessionController extends StateNotifier<SessionState> {
  SessionController(this._ref)
      : super(
          const SessionState(
            stage: AppAuthStage.loading,
            roleMode: AppRoleMode.viewer,
            biometricEnabled: false,
            autoLockSeconds: AppConstants.defaultAutoLockSeconds,
          ),
        ) {
    initialize();
  }

  final Ref _ref;

  Future<void> initialize() async {
    final AuthService auth = _ref.read(authServiceProvider);
    final RoleGuard guard = _ref.read(roleGuardProvider);
    final bool setupDone = await auth.isSetupCompleted();
    final AppRoleMode mode = await auth.getStoredRoleMode();
    final bool bio = await auth.isBiometricEnabled();
    final int autoLock = await auth.getAutoLockSeconds();

    guard.updateSession(mode: mode, unlocked: false);
    state = SessionState(
      stage: setupDone ? AppAuthStage.locked : AppAuthStage.needsSetup,
      roleMode: mode,
      biometricEnabled: bio,
      autoLockSeconds: autoLock,
    );
  }

  Future<void> completeSetup({
    required String pin,
    required AppRoleMode roleMode,
    required bool enableBiometric,
  }) async {
    final AuthService auth = _ref.read(authServiceProvider);
    final RoleGuard guard = _ref.read(roleGuardProvider);
    await auth.configurePin(pin, roleMode: roleMode);
    await auth.setBiometricEnabled(enableBiometric);
    if (roleMode == AppRoleMode.treasurer) {
      await auth.getOrCreateTreasurerSigningKeys();
    }
    guard.updateSession(mode: roleMode, unlocked: true);

    // Sinkronkan mode pada profil SQLite
    final ProfileRepository profileRepo =
        await _ref.read(profileRepositoryProvider.future);
    await profileRepo.updateModeAndLabel(
      mode: roleMode,
      deviceLabel: roleMode == AppRoleMode.treasurer
          ? 'Perangkat Bendahara Utama'
          : 'Perangkat Pengurus Baca-Saja',
    );

    state = state.copyWith(
      stage: AppAuthStage.unlocked,
      roleMode: roleMode,
      biometricEnabled: enableBiometric,
    );
    _ref.invalidate(appProfileProvider);
  }

  void markUnlocked() {
    final RoleGuard guard = _ref.read(roleGuardProvider);
    guard.updateSession(mode: state.roleMode, unlocked: true);
    state = state.copyWith(stage: AppAuthStage.unlocked);
  }

  void lockApp() {
    if (state.stage == AppAuthStage.needsSetup ||
        state.stage == AppAuthStage.loading) {
      return;
    }
    _ref.read(roleGuardProvider).lock();
    state = state.copyWith(stage: AppAuthStage.locked);
  }

  Future<void> updateBiometricEnabled(bool enabled) async {
    await _ref.read(authServiceProvider).setBiometricEnabled(enabled);
    state = state.copyWith(biometricEnabled: enabled);
  }

  Future<void> updateAutoLockSeconds(int seconds) async {
    await _ref.read(authServiceProvider).setAutoLockSeconds(seconds);
    state = state.copyWith(autoLockSeconds: seconds);
  }

  Future<void> switchRoleMode(AppRoleMode newMode) async {
    final AuthService auth = _ref.read(authServiceProvider);
    final RoleGuard guard = _ref.read(roleGuardProvider);
    await auth.setStoredRoleMode(newMode);
    if (newMode == AppRoleMode.treasurer) {
      await auth.getOrCreateTreasurerSigningKeys();
    }
    guard.updateSession(mode: newMode, unlocked: state.stage == AppAuthStage.unlocked);

    final ProfileRepository profileRepo =
        await _ref.read(profileRepositoryProvider.future);
    await profileRepo.updateModeAndLabel(
      mode: newMode,
      deviceLabel: newMode == AppRoleMode.treasurer
          ? 'Perangkat Bendahara Utama'
          : 'Perangkat Pengurus Baca-Saja',
    );

    state = state.copyWith(roleMode: newMode);
    _ref.invalidate(appProfileProvider);
  }
}

final StateNotifierProvider<SessionController, SessionState>
    sessionControllerProvider =
    StateNotifierProvider<SessionController, SessionState>(
  (Ref ref) => SessionController(ref),
);

// --- Reactive Data Providers (di-refresh dengan trigger integer sederhana) ---
final StateProvider<int> dataRefreshTickProvider =
    StateProvider<int>((Ref ref) => 0);

void notifyFinanceDataChanged(WidgetRef ref) {
  ref.read(dataRefreshTickProvider.notifier).state++;
}

final FutureProvider<FinanceSummary> financeSummaryProvider =
    FutureProvider<FinanceSummary>((Ref ref) async {
  ref.watch(dataRefreshTickProvider);
  final FinanceRepository repo =
      await ref.watch(financeRepositoryProvider.future);
  return repo.getSummary();
});

final FutureProvider<List<FinanceTransaction>> recentTransactionsProvider =
    FutureProvider<List<FinanceTransaction>>((Ref ref) async {
  ref.watch(dataRefreshTickProvider);
  final FinanceRepository repo =
      await ref.watch(financeRepositoryProvider.future);
  return repo.listTransactions(limit: 5);
});

final FutureProvider<AppProfile> appProfileProvider =
    FutureProvider<AppProfile>((Ref ref) async {
  ref.watch(dataRefreshTickProvider);
  final ProfileRepository repo =
      await ref.watch(profileRepositoryProvider.future);
  return repo.getProfile();
});

final FutureProviderFamily<List<CategoryItem>, TransactionType>
    categoriesByTypeProvider =
    FutureProvider.family<List<CategoryItem>, TransactionType>(
  (Ref ref, TransactionType type) async {
    ref.watch(dataRefreshTickProvider);
    final FinanceRepository repo =
        await ref.watch(financeRepositoryProvider.future);
    return repo.getCategories(type: type);
  },
);

final FutureProvider<List<AuditLogEntry>> auditLogListProvider =
    FutureProvider<List<AuditLogEntry>>((Ref ref) async {
  ref.watch(dataRefreshTickProvider);
  final AuditRepository repo = await ref.watch(auditRepositoryProvider.future);
  return repo.listAll(limit: 100);
});

final FutureProvider<List<SnapshotImportRecord>> snapshotHistoryProvider =
    FutureProvider<List<SnapshotImportRecord>>((Ref ref) async {
  ref.watch(dataRefreshTickProvider);
  final ProfileRepository repo =
      await ref.watch(profileRepositoryProvider.future);
  return repo.listSnapshotImports(limit: 20);
});
