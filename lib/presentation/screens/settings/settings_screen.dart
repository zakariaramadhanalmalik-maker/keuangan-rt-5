import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../state/app_providers.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/section_card.dart';
import '../../widgets/status_badge.dart';
import 'backup_snapshot_screen.dart';
import 'security_audit_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    _checkBio();
  }

  Future<void> _checkBio() async {
    final bool available =
        await ref.read(biometricServiceProvider).isBiometricAvailable();
    if (mounted) {
      setState(() => _biometricAvailable = available);
    }
  }

  Future<void> _promptChangePin() async {
    final TextEditingController oldCtrl = TextEditingController();
    final TextEditingController newCtrl = TextEditingController();
    final TextEditingController confirmCtrl = TextEditingController();

    final bool? done = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) {
        String? error;
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setLocal) {
            return AlertDialog(
              backgroundColor: DesignTokens.pureWhite,
              title: const Text(
                'Ubah PIN 6 Digit',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                    controller: oldCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'PIN Lama',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: newCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'PIN Baru (6 digit)',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Konfirmasi PIN Baru',
                      counterText: '',
                    ),
                  ),
                  if (error != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: DesignTokens.expenseRed,
                      ),
                    ),
                  ],
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: () async {
                    if (newCtrl.text != confirmCtrl.text) {
                      setLocal(() => error = 'Konfirmasi PIN baru tidak cocok.');
                      return;
                    }
                    try {
                      await ref.read(authServiceProvider).changePin(
                            currentPin: oldCtrl.text,
                            newPin: newCtrl.text,
                          );
                      if (ctx.mounted) {
                        Navigator.of(ctx).pop(true);
                      }
                    } on AppException catch (e) {
                      setLocal(() => error = e.message);
                    }
                  },
                  child: const Text('Simpan PIN'),
                ),
              ],
            );
          },
        );
      },
    );

    oldCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
    if (done == true && mounted) {
      showAppSnackBar(context, 'PIN berhasil diperbarui.');
    }
  }

  Future<void> _confirmSwitchRole(AppRoleMode targetMode) async {
    final bool ok = await showAppConfirmDialog(
      context,
      title: 'Ubah Mode Perangkat?',
      message: targetMode == AppRoleMode.treasurer
          ? 'Peralihan ke Mode Bendahara memungkinkan pencatatan dan perubahan buku kas lokal di ponsel ini. Pastikan perangkat ini adalah buku induk utama.'
          : 'Peralihan ke Mode Pengurus Lain (Baca-Saja) akan mengunci seluruh tombol tambah, koreksi, dan pembatalan transaksi di lapisan repositori.',
      confirmLabel: 'Ubah Mode',
    );
    if (!ok || !mounted) {
      return;
    }
    await ref.read(sessionControllerProvider.notifier).switchRoleMode(targetMode);
    if (mounted) {
      showAppSnackBar(context, 'Mode aktif diubah ke ${targetMode.label}.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final SessionState session = ref.watch(sessionControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan & Keamanan')),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space16),
        children: <Widget>[
          // Status Identitas & Peran
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text(
                      AppConstants.rtRwLabel,
                      style: DesignTokens.rtRwTitle,
                    ),
                    StatusBadge(
                      label: session.roleMode.canWrite
                          ? 'Bendahara'
                          : 'Baca-Saja',
                      backgroundColor: session.roleMode.canWrite
                          ? DesignTokens.greenSoftBg
                          : DesignTokens.warningSoftBg,
                      textColor: session.roleMode.canWrite
                          ? DesignTokens.brandGreen
                          : DesignTokens.warningAmber,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                const Text(
                  AppConstants.locationLabel,
                  style: DesignTokens.locationSubtitle,
                ),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.swap_horiz_rounded),
                  title: const Text('Mode Peran Lokal'),
                  subtitle: Text(session.roleMode.label),
                  trailing: TextButton(
                    onPressed: () => _confirmSwitchRole(
                      session.roleMode == AppRoleMode.treasurer
                          ? AppRoleMode.viewer
                          : AppRoleMode.treasurer,
                    ),
                    child: const Text('Ganti'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Data, Cadangan & Snapshot
          SectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: <Widget>[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.backup_outlined,
                    color: DesignTokens.brandGreen,
                  ),
                  title: const Text('Cadangan & Snapshot Terenkripsi'),
                  subtitle: const Text(
                    'Backup AES-256-GCM (.rtbak) & snapshot Ed25519 (.rtsnap)',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const BackupSnapshotScreen(),
                      ),
                    );
                  },
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.verified_user_outlined,
                    color: DesignTokens.brandGreen,
                  ),
                  title: const Text('Audit & Verifikasi Integritas'),
                  subtitle: const Text(
                    'Periksa rantai hash SHA-256 tabel audit_log',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const SecurityAuditScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Keamanan Lokal
          SectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: <Widget>[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.pin_outlined),
                  title: const Text('Ubah PIN Lokal'),
                  subtitle: const Text('Verifikator PBKDF2-HMAC-SHA256 bersalt'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _promptChangePin,
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.fingerprint_rounded),
                  value: session.biometricEnabled,
                  activeColor: DesignTokens.brandGreen,
                  onChanged: _biometricAvailable
                      ? (bool value) => ref
                          .read(sessionControllerProvider.notifier)
                          .updateBiometricEnabled(value)
                      : null,
                  title: const Text('Kunci Biometrik Android'),
                  subtitle: Text(
                    _biometricAvailable
                        ? 'Buka cepat dengan sidik jari/wajah'
                        : 'Biometrik tidak tersedia atau belum diatur di ponsel',
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Kunci Otomatis Saat Latar Belakang'),
                  trailing: DropdownButton<int>(
                    value: session.autoLockSeconds,
                    underline: const SizedBox.shrink(),
                    items: const <DropdownMenuItem<int>>[
                      DropdownMenuItem<int>(value: 0, child: Text('Langsung')),
                      DropdownMenuItem<int>(value: 30, child: Text('30 detik')),
                      DropdownMenuItem<int>(value: 60, child: Text('1 menit')),
                      DropdownMenuItem<int>(value: 300, child: Text('5 menit')),
                    ],
                    onChanged: (int? seconds) {
                      if (seconds != null) {
                        ref
                            .read(sessionControllerProvider.notifier)
                            .updateAutoLockSeconds(seconds);
                      }
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.lock_outline_rounded,
                    color: DesignTokens.expenseRed,
                  ),
                  title: const Text('Kunci Aplikasi Sekarang'),
                  onTap: () {
                    ref.read(sessionControllerProvider.notifier).lockApp();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Keuangan RT 005 / RW 006 v${AppConstants.appVersionLabel}\nTanpa server • Tanpa izin internet • Enkripsi SQLCipher AES-256',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: DesignTokens.textMuted),
          ),
        ],
      ),
    );
  }
}
