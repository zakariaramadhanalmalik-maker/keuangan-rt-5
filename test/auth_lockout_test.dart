import 'package:flutter_test/flutter_test.dart';
import 'package:keuangan_rt_005_rw_006/core/constants/app_constants.dart';
import 'package:keuangan_rt_005_rw_006/core/errors/app_exceptions.dart';
import 'package:keuangan_rt_005_rw_006/core/security/auth_service.dart';
import 'package:keuangan_rt_005_rw_006/core/security/crypto_service.dart';
import 'package:keuangan_rt_005_rw_006/core/security/secure_storage_service.dart';

class _InMemorySecretStore implements KeyValueSecretStore {
  final Map<String, String> _data = <String, String>{};

  @override
  Future<void> delete(String key) async => _data.remove(key);

  @override
  Future<void> deleteAll() async => _data.clear();

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;
}

void main() {
  late _InMemorySecretStore store;
  late CryptoService crypto;
  late DateTime fakeNow;
  late AuthService auth;

  setUp(() {
    store = _InMemorySecretStore();
    crypto = CryptoService();
    fakeNow = DateTime.utc(2026, 12, 31, 13, 0, 0);
    auth = AuthService(
      secretStore: store,
      cryptoService: crypto,
      pinIterations: 10000, // Cepat untuk pengujian unit, produksi memakai 120.000
      clockUtc: () => fakeNow,
    );
  });

  test('PIN valid tersimpan sebagai hash bersalt, bukan teks polos', () async {
    await auth.configurePin('482915', roleMode: AppRoleMode.treasurer);

    final String? storedHash = await store.read(SecureStorageService.keyPinHash);
    final String? storedSalt = await store.read(SecureStorageService.keyPinSalt);
    expect(storedHash, isNotNull);
    expect(storedSalt, isNotNull);
    expect(storedHash, isNot(contains('482915')));

    expect(await auth.verifyPin('482915'), isTrue);
    expect(await auth.verifyPin('999999'), isFalse);
  });

  test('Menolak pola PIN lemah saat konfigurasi awal', () async {
    expect(
      () => auth.configurePin('123456', roleMode: AppRoleMode.treasurer),
      throwsA(isA<ValidationException>()),
    );
    expect(
      () => auth.configurePin('111111', roleMode: AppRoleMode.treasurer),
      throwsA(isA<ValidationException>()),
    );
  });

  test('Memicu penguncian sementara persisten setelah 5 percobaan salah', () async {
    await auth.configurePin('482915', roleMode: AppRoleMode.treasurer);

    for (int i = 0; i < 4; i++) {
      expect(await auth.verifyPin('102938'), isFalse);
    }

    // Percobaan ke-5 harus memicu AccountLockedException
    await expectLater(
      () => auth.verifyPin('102938'),
      throwsA(isA<AccountLockedException>()),
    );

    // Simulasikan aplikasi ditutup & dibuka kembali (instance baru membaca store yang sama)
    final AuthService reopenedAuth = AuthService(
      secretStore: store,
      cryptoService: crypto,
      pinIterations: 10000,
      clockUtc: () => fakeNow,
    );

    await expectLater(
      () => reopenedAuth.verifyPin('482915'),
      throwsA(isA<AccountLockedException>()),
    );

    // Setelah masa penguncian 30 detik lewat, PIN benar kembali diterima
    fakeNow = fakeNow.add(const Duration(seconds: 31));
    expect(await reopenedAuth.verifyPin('482915'), isTrue);
  });
}
