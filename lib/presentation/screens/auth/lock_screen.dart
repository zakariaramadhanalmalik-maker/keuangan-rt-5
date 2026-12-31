import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/security/auth_service.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../state/app_providers.dart';
import '../../widgets/pin_keypad.dart';
import '../../widgets/section_card.dart';

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String _pin = '';
  bool _verifying = false;
  String? _errorMessage;
  DateTime? _lockedUntil;
  Timer? _countdownTimer;
  int _remainingLockSec = 0;

  @override
  void initState() {
    super.initState();
    _syncLockoutState();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncLockoutState() async {
    final LockoutStatus status =
        await ref.read(authServiceProvider).getLockoutStatus();
    if (!mounted) {
      return;
    }
    if (status.lockedUntil != null &&
        status.lockedUntil!.isAfter(DateTime.now().toUtc())) {
      _startLockoutCountdown(status.lockedUntil!);
    } else {
      final SessionState session = ref.read(sessionControllerProvider);
      if (session.biometricEnabled) {
        unawaited(_tryBiometric());
      }
    }
  }

  void _startLockoutCountdown(DateTime untilUtc) {
    _countdownTimer?.cancel();
    setState(() {
      _lockedUntil = untilUtc;
      _remainingLockSec =
          untilUtc.difference(DateTime.now().toUtc()).inSeconds.clamp(0, 86400);
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final int left =
          untilUtc.difference(DateTime.now().toUtc()).inSeconds;
      if (left <= 0) {
        timer.cancel();
        setState(() {
          _lockedUntil = null;
          _remainingLockSec = 0;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _remainingLockSec = left;
        });
      }
    });
  }

  bool get _isLockedOut =>
      _lockedUntil != null && _remainingLockSec > 0;

  Future<void> _onDigit(String digit) async {
    if (_verifying || _isLockedOut || _pin.length >= AppConstants.pinLength) {
      return;
    }
    setState(() {
      _pin += digit;
      _errorMessage = null;
    });

    if (_pin.length == AppConstants.pinLength) {
      await _verifyPin();
    }
  }

  void _onBackspace() {
    if (_verifying || _isLockedOut || _pin.isEmpty) {
      return;
    }
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _errorMessage = null;
    });
  }

  Future<void> _verifyPin() async {
    setState(() {
      _verifying = true;
    });
    try {
      final bool ok = await ref.read(authServiceProvider).verifyPin(_pin);
      if (!mounted) {
        return;
      }
      if (ok) {
        ref.read(sessionControllerProvider.notifier).markUnlocked();
      } else {
        final LockoutStatus status =
            await ref.read(authServiceProvider).getLockoutStatus();
        final int remainingTries =
            (AuthService.maxAttemptsBeforeLock - status.failedAttempts)
                .clamp(0, AuthService.maxAttemptsBeforeLock);
        setState(() {
          _pin = '';
          _verifying = false;
          _errorMessage = remainingTries > 0
              ? 'PIN tidak sesuai. Sisa $remainingTries percobaan sebelum terkunci sementara.'
              : 'PIN tidak sesuai.';
        });
      }
    } on AccountLockedException catch (e) {
      if (mounted) {
        setState(() {
          _pin = '';
          _verifying = false;
          _errorMessage = e.message;
        });
        _startLockoutCountdown(e.lockedUntil);
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _pin = '';
          _verifying = false;
          _errorMessage = e.message;
        });
      }
    }
  }

  Future<void> _tryBiometric() async {
    if (_isLockedOut || _verifying) {
      return;
    }
    final bool available =
        await ref.read(biometricServiceProvider).isBiometricAvailable();
    if (!available) {
      return;
    }
    final bool ok = await ref.read(biometricServiceProvider).authenticate();
    if (ok && mounted) {
      ref.read(sessionControllerProvider.notifier).markUnlocked();
    }
  }

  @override
  Widget build(BuildContext context) {
    final SessionState session = ref.watch(sessionControllerProvider);

    return Scaffold(
      backgroundColor: DesignTokens.pageBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(DesignTokens.space20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SectionCard(
                padding: const EdgeInsets.all(DesignTokens.space24),
                child: Column(
                  children: <Widget>[
                    Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(
                        color: DesignTokens.greenSoftBg,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        color: DesignTokens.brandGreen,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      AppConstants.appTitle,
                      style: DesignTokens.appBrandTitle,
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '${AppConstants.rtRwLabel} • ${AppConstants.locationLabel}',
                      textAlign: TextAlign.center,
                      style: DesignTokens.bodyMuted,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _isLockedOut
                          ? 'Aplikasi Terkunci Sementara'
                          : 'Masukkan PIN 6 Digit',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isLockedOut
                          ? 'Coba kembali dalam $_remainingLockSec detik.'
                          : 'Mode aktif: ${session.roleMode.label}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: DesignTokens.textMuted,
                      ),
                    ),
                    if (_errorMessage != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: DesignTokens.redSoftBg,
                          borderRadius:
                              BorderRadius.circular(DesignTokens.radiusSmall),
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
                    if (_verifying)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: CircularProgressIndicator(
                          color: DesignTokens.brandGreen,
                        ),
                      )
                    else
                      PinKeypad(
                        pinLength: AppConstants.pinLength,
                        currentLength: _pin.length,
                        enabled: !_isLockedOut,
                        onDigit: _onDigit,
                        onBackspace: _onBackspace,
                        leftAction: session.biometricEnabled && !_isLockedOut
                            ? InkWell(
                                onTap: _tryBiometric,
                                borderRadius: BorderRadius.circular(30),
                                child: const Icon(
                                  Icons.fingerprint_rounded,
                                  color: DesignTokens.brandGreen,
                                  size: 30,
                                ),
                              )
                            : null,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
