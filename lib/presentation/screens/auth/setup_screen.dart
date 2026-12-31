import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../core/utils/input_validators.dart';
import '../../../state/app_providers.dart';
import '../../widgets/pin_keypad.dart';
import '../../widgets/section_card.dart';

class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  int _step = 0; // 0: pilih peran, 1: buat PIN, 2: konfirmasi PIN
  AppRoleMode _selectedRole = AppRoleMode.treasurer;
  bool _enableBiometric = false;
  bool _biometricAvailable = false;
  bool _submitting = false;
  String _firstPin = '';
  String _currentPin = '';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final bool available =
        await ref.read(biometricServiceProvider).isBiometricAvailable();
    if (mounted) {
      setState(() {
        _biometricAvailable = available;
      });
    }
  }

  void _onDigit(String digit) {
    if (_submitting || _currentPin.length >= AppConstants.pinLength) {
      return;
    }
    setState(() {
      _currentPin += digit;
      _errorMessage = null;
    });

    if (_currentPin.length == AppConstants.pinLength) {
      if (_step == 1) {
        try {
          InputValidators.validatePin(_currentPin);
          setState(() {
            _firstPin = _currentPin;
            _currentPin = '';
            _step = 2;
          });
        } on ValidationException catch (e) {
          setState(() {
            _currentPin = '';
            _errorMessage = e.message;
          });
        }
      } else if (_step == 2) {
        _finishSetup();
      }
    }
  }

  void _onBackspace() {
    if (_submitting || _currentPin.isEmpty) {
      return;
    }
    setState(() {
      _currentPin = _currentPin.substring(0, _currentPin.length - 1);
      _errorMessage = null;
    });
  }

  Future<void> _finishSetup() async {
    if (_currentPin != _firstPin) {
      setState(() {
        _currentPin = '';
        _errorMessage = 'Konfirmasi PIN tidak cocok. Silakan ulangi.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(sessionControllerProvider.notifier).completeSetup(
            pin: _firstPin,
            roleMode: _selectedRole,
            enableBiometric: _biometricAvailable && _enableBiometric,
          );
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _currentPin = '';
          _firstPin = '';
          _step = 1;
          _errorMessage = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _currentPin = '';
          _errorMessage =
              'Gagal menyiapkan brankas lokal. Pastikan ruang penyimpanan ponsel cukup.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DesignTokens.pageBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(DesignTokens.space20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: _step == 0 ? _buildRoleSelection() : _buildPinSetup(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoleSelection() {
    return SectionCard(
      padding: const EdgeInsets.all(DesignTokens.space20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            AppConstants.appTitle,
            style: DesignTokens.appBrandTitle,
          ),
          const SizedBox(height: 4),
          const Text(AppConstants.rtRwLabel, style: DesignTokens.rtRwTitle),
          const Text(
            AppConstants.locationLabel,
            style: DesignTokens.locationSubtitle,
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 16),
          const Text(
            'Pengaturan Awal Perangkat',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Aplikasi berjalan 100% offline dengan database terenkripsi AES-256 (SQLCipher). Pilih peran perangkat ini:',
            style: DesignTokens.bodyMuted,
          ),
          const SizedBox(height: 16),
          _roleOptionCard(
            mode: AppRoleMode.treasurer,
            title: 'Bendahara (Pengelola Utama)',
            subtitle:
                'Memegang buku induk kas lokal, mencatat uang masuk/keluar, koreksi, pembatalan, backup, dan membuat snapshot bertanda tangan.',
            icon: Icons.admin_panel_settings_outlined,
          ),
          const SizedBox(height: 12),
          _roleOptionCard(
            mode: AppRoleMode.viewer,
            title: 'Pengurus Lain (Baca-Saja)',
            subtitle:
                'Mengimpor file snapshot terenkripsi dari Bendahara untuk memeriksa saldo, riwayat kas, dan rekap tanpa mengubah buku utama.',
            icon: Icons.visibility_outlined,
          ),
          if (_biometricAvailable) ...<Widget>[
            const SizedBox(height: 14),
            SwitchListTile(
              value: _enableBiometric,
              onChanged: (bool val) => setState(() => _enableBiometric = val),
              contentPadding: EdgeInsets.zero,
              activeColor: DesignTokens.brandGreen,
              title: const Text(
                'Aktifkan buka kunci biometrik',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Gunakan sidik jari/wajah sebagai pendamping PIN lokal.',
                style: TextStyle(fontSize: 12, color: DesignTokens.textMuted),
              ),
            ),
          ],
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () => setState(() => _step = 1),
            child: const Text('Lanjut Buat PIN 6 Digit'),
          ),
        ],
      ),
    );
  }

  Widget _roleOptionCard({
    required AppRoleMode mode,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final bool selected = _selectedRole == mode;
    return InkWell(
      onTap: () => setState(() => _selectedRole = mode),
      borderRadius: BorderRadius.circular(DesignTokens.radiusMedium),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? DesignTokens.greenSoftBg
              : DesignTokens.pureWhite,
          borderRadius: BorderRadius.circular(DesignTokens.radiusMedium),
          border: Border.all(
            color: selected
                ? DesignTokens.brandGreen
                : DesignTokens.borderSubtle,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              icon,
              color: selected
                  ? DesignTokens.brandGreen
                  : DesignTokens.textSecondary,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: DesignTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: DesignTokens.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinSetup() {
    final bool confirming = _step == 2;
    return SectionCard(
      padding: const EdgeInsets.all(DesignTokens.space24),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                onPressed: _submitting
                    ? null
                    : () => setState(() {
                          _currentPin = '';
                          _errorMessage = null;
                          _step = confirming ? 1 : 0;
                        }),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const Expanded(
                child: Text(
                  'Keamanan PIN Lokal',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            confirming ? 'Konfirmasi PIN Anda' : 'Buat PIN 6 Digit Baru',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            confirming
                ? 'Masukkan kembali 6 digit PIN yang sama untuk memastikan.'
                : 'PIN disimpan sebagai hash PBKDF2-HMAC-SHA256 bersalt acak di Android Keystore.',
            textAlign: TextAlign.center,
            style: DesignTokens.bodyMuted,
          ),
          if (_errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: DesignTokens.redSoftBg,
                borderRadius: BorderRadius.circular(DesignTokens.radiusSmall),
                border: Border.all(color: DesignTokens.redBorder),
              ),
              child: Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: DesignTokens.expenseRed,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          if (_submitting)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: <Widget>[
                  CircularProgressIndicator(color: DesignTokens.brandGreen),
                  SizedBox(height: 12),
                  Text(
                    'Mengamankan kunci di Android Keystore...',
                    style: DesignTokens.bodyMuted,
                  ),
                ],
              ),
            )
          else
            PinKeypad(
              pinLength: AppConstants.pinLength,
              currentLength: _currentPin.length,
              onDigit: _onDigit,
              onBackspace: _onBackspace,
            ),
        ],
      ),
    );
  }
}
