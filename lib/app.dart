import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/design_tokens.dart';
import 'presentation/screens/auth/lock_screen.dart';
import 'presentation/screens/auth/setup_screen.dart';
import 'presentation/screens/home/main_shell.dart';
import 'state/app_providers.dart';

class KeuanganRtApp extends ConsumerStatefulWidget {
  const KeuanganRtApp({super.key});

  @override
  ConsumerState<KeuanganRtApp> createState() => _KeuanganRtAppState();
}

class _KeuanganRtAppState extends ConsumerState<KeuanganRtApp>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;
  Timer? _inactivityTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(ref.read(screenSecurityServiceProvider).enableSecureScreen());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _inactivityTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final SessionState session = ref.read(sessionControllerProvider);
    if (session.stage != AppAuthStage.unlocked) {
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt = DateTime.now().toUtc();
      _inactivityTimer?.cancel();
    } else if (state == AppLifecycleState.resumed) {
      final DateTime? leftAt = _backgroundedAt;
      _backgroundedAt = null;
      if (leftAt != null) {
        final int elapsedSec =
            DateTime.now().toUtc().difference(leftAt).inSeconds;
        if (elapsedSec >= session.autoLockSeconds) {
          ref.read(sessionControllerProvider.notifier).lockApp();
          return;
        }
      }
      _resetInactivityTimer();
    }
  }

  void _resetInactivityTimer() {
    _inactivityTimer?.cancel();
    final SessionState session = ref.read(sessionControllerProvider);
    if (session.stage != AppAuthStage.unlocked) {
      return;
    }
    final int timeoutSec = session.autoLockSeconds <= 0
        ? 300
        : session.autoLockSeconds;
    _inactivityTimer = Timer(Duration(seconds: timeoutSec), () {
      if (mounted) {
        ref.read(sessionControllerProvider.notifier).lockApp();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final SessionState session = ref.watch(sessionControllerProvider);

    Widget home;
    switch (session.stage) {
      case AppAuthStage.loading:
        home = const Scaffold(
          backgroundColor: DesignTokens.pureWhite,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                CircularProgressIndicator(color: DesignTokens.brandGreen),
                SizedBox(height: 16),
                Text(
                  'Menyiapkan brankas terenkripsi lokal...',
                  style: DesignTokens.bodyMuted,
                ),
              ],
            ),
          ),
        );
        break;
      case AppAuthStage.needsSetup:
        home = const SetupScreen();
        break;
      case AppAuthStage.locked:
        home = const LockScreen();
        break;
      case AppAuthStage.unlocked:
        home = const MainShell();
        break;
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetInactivityTimer(),
      onPointerMove: (_) => _resetInactivityTimer(),
      child: MaterialApp(
        title: 'Keuangan RT 005 / RW 006',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('id', 'ID'),
        supportedLocales: const <Locale>[
          Locale('id', 'ID'),
        ],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      ),
    );
  }
}
