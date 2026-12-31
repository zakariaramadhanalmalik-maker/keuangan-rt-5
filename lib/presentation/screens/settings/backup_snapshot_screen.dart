import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/security/crypto_service.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_wib_formatter.dart';
import '../../../data/models/snapshot_metadata.dart';
import '../../../services/backup_service.dart';
import '../../../services/report_export_service.dart';
import '../../../services/snapshot_service.dart';
import '../../../state/app_providers.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/section_card.dart';

class BackupSnapshotScreen extends ConsumerStatefulWidget {
  const BackupSnapshotScreen({super.key});

  @override
  ConsumerState<BackupSnapshotScreen> createState() =>
      _BackupSnapshotScreenState();
}

class _BackupSnapshotScreenState extends ConsumerState<BackupSnapshotScreen> {
  bool _busy = false;
  String? _myFingerprint;
  String? _pairedFingerprint;

  @override
  void initState() {
    super.initState();
    _loadFingerprints();
  }

  Future<void> _loadFingerprints() async {
    final SessionState session = ref.read(sessionControllerProvider);
    final auth = ref.read(authServiceProvider);
    final CryptoService crypto = ref.read(cryptoServiceProvider);

    String? myFp;
    if (session.roleMode.canWrite) {
      final Ed25519KeyMaterial keys =
          await auth.getOrCreateTreasurerSigningKeys();
      myFp = keys.fingerprint;
    }

    final String? pairedPub = await auth.getPairedTreasurerPublicKey();
    String? pairedFp;
    if (pairedPub != null && pairedPub.isNotEmpty) {
      pairedFp = await crypto.computePublicKeyFingerprintFromBase64(pairedPub);
    }

    if (mounted) {
      setState(() {
        _myFingerprint = myFp;
        _pairedFingerprint = pairedFp;
      });
    }
  }

  Future<String?> _askPassphrase({
    required String title,
    required String description,
    bool requireStrongConfirm = false,
  }) async {
    final TextEditingController passCtrl = TextEditingController();
    final TextEditingController confirmCtrl = TextEditingController();
    final String? result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) {
        String? error;
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setLocal) {
            return AlertDialog(
              backgroundColor: DesignTokens.pureWhite,
              title: Text(
                title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(description, style: DesignTokens.bodyMuted),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Frasa sandi enkripsi',
                      hintText: 'Min. 10 karakter (huruf + angka)',
                    ),
                  ),
                  if (requireStrongConfirm) ...<Widget>[
                    const SizedBox(height: 10),
                    TextField(
                      controller: confirmCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Ulangi frasa sandi',
                      ),
                    ),
                  ],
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
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: () {
                    if (passCtrl.text.isEmpty) {
                      setLocal(() => error = 'Frasa sandi tidak boleh kosong.');
                      return;
                    }
                    if (requireStrongConfirm && passCtrl.text != confirmCtrl.text) {
                      setLocal(() => error = 'Konfirmasi frasa sandi tidak cocok.');
                      return;
                    }
                    Navigator.of(ctx).pop(passCtrl.text);
                  },
                  child: const Text('Lanjutkan'),
                ),
              ],
            );
          },
        );
      },
    );
    passCtrl.dispose();
    confirmCtrl.dispose();
    return result;
  }

  Future<void> _exportBackup() async {
    final String? passphrase = await _askPassphrase(
      title: 'Buat Cadangan Terenkripsi',
      description:
          'File cadangan (.rtbak) dienkripsi dengan AES-256-GCM. Simpan frasa sandi ini di tempat aman; tanpa frasa sandi, cadangan tidak bisa dibuka.',
      requireStrongConfirm: true,
    );
    if (passphrase == null || !mounted) {
      return;
    }

    setState(() => _busy = true);
    try {
      final BackupService backupService =
          await ref.read(backupServiceProvider.future);
      final Uint8List bytes = await backupService.exportEncryptedBackupBytes(
        passphrase: passphrase,
      );
      final ReportExportService exporter =
          ref.read(reportExportServiceProvider);
      final File file = await exporter.writeExportBytes(
        fileName:
            'Cadangan_RT005_${DateWibFormatter.fileTimestampNow()}.${AppConstants.backupExtension}',
        bytes: bytes,
      );
      await exporter.shareFile(
        file,
        subject: 'Cadangan Terenkripsi Keuangan RT 005 / RW 006',
        text: 'Cadangan terenkripsi AES-256-GCM Keuangan RT 005 / RW 006.',
      );
      if (mounted) {
        showAppSnackBar(context, 'File cadangan terenkripsi berhasil dibuat.');
      }
    } on AppException catch (e) {
      if (mounted) {
        showAppSnackBar(context, e.message, isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _restoreBackup() async {
    final FilePickerResult? picked = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty || !mounted) {
      return;
    }

    final PlatformFile pf = picked.files.first;
    final Uint8List? bytes =
        pf.bytes ?? (pf.path != null ? await File(pf.path!).readAsBytes() : null);
    if (!mounted) {
      return;
    }
    if (bytes == null) {
      showAppSnackBar(context, 'Gagal membaca file cadangan.', isError: true);
      return;
    }

    final String? passphrase = await _askPassphrase(
      title: 'Pulihkan Cadangan (.rtbak)',
      description:
          'Masukkan frasa sandi file cadangan. Seluruh isi akan divalidasi (MAC GCM, SHA-256, dan rantai hash audit) sebelum mengganti database aktif.',
    );
    if (passphrase == null || !mounted) {
      return;
    }

    setState(() => _busy = true);
    try {
      final BackupService backupService =
          await ref.read(backupServiceProvider.future);
      final BackupRestoreResult result =
          await backupService.restoreFromEncryptedBackupBytes(
        backupBytes: bytes,
        passphrase: passphrase,
      );
      notifyFinanceDataChanged(ref);
      if (mounted) {
        showAppSnackBar(
          context,
          'Pemulihan berhasil: ${result.restoredTransactions} transaksi & ${result.restoredAuditEntries} entri audit.',
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        showAppSnackBar(context, e.message, isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _exportSnapshot() async {
    final String? passphrase = await _askPassphrase(
      title: 'Buat Snapshot Pengurus (.rtsnap)',
      description:
          'Snapshot ini dienkripsi AES-256-GCM dan ditandatangani secara digital dengan kunci Ed25519 perangkat Bendahara. Berikan frasa sandi kepada pengurus melalui jalur terpisah.',
      requireStrongConfirm: true,
    );
    if (passphrase == null || !mounted) {
      return;
    }

    setState(() => _busy = true);
    try {
      final SnapshotService snapshotService =
          await ref.read(snapshotServiceProvider.future);
      final SnapshotExportResult result =
          await snapshotService.exportSignedEncryptedSnapshot(
        sharedPassphrase: passphrase,
      );
      final ReportExportService exporter =
          ref.read(reportExportServiceProvider);
      final File file = await exporter.writeExportBytes(
        fileName:
            'Snapshot_RT005_Seq${result.snapshotSeq}_${DateWibFormatter.fileTimestampNow()}.${AppConstants.snapshotExtension}',
        bytes: result.bytes,
      );
      await exporter.shareFile(
        file,
        subject: 'Snapshot Keuangan RT 005 #${result.snapshotSeq}',
        text:
            'Snapshot terenkripsi & bertanda tangan Ed25519 #${result.snapshotSeq}.\nSidik jari Bendahara: ${result.signerFingerprint}',
      );
      notifyFinanceDataChanged(ref);
      if (mounted) {
        showAppSnackBar(
          context,
          'Snapshot #${result.snapshotSeq} berhasil dibuat dan ditandatangani.',
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        showAppSnackBar(context, e.message, isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _importSnapshot() async {
    final FilePickerResult? picked = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty || !mounted) {
      return;
    }

    final PlatformFile pf = picked.files.first;
    final Uint8List? bytes =
        pf.bytes ?? (pf.path != null ? await File(pf.path!).readAsBytes() : null);
    if (!mounted) {
      return;
    }
    if (bytes == null) {
      showAppSnackBar(context, 'Gagal membaca file snapshot.', isError: true);
      return;
    }

    final String? passphrase = await _askPassphrase(
      title: 'Impor Snapshot Bendahara (.rtsnap)',
      description:
          'Masukkan frasa sandi snapshot dari Bendahara. Tanda tangan Ed25519 dan rantai hash audit akan diverifikasi otomatis.',
    );
    if (passphrase == null || !mounted) {
      return;
    }

    setState(() => _busy = true);
    try {
      final SnapshotService snapshotService =
          await ref.read(snapshotServiceProvider.future);
      final SnapshotImportPreview preview =
          await snapshotService.verifyAndPreviewSnapshot(
        snapshotBytes: bytes,
        sharedPassphrase: passphrase,
      );
      if (!mounted) {
        return;
      }

      final bool confirmed = await showAppConfirmDialog(
        context,
        title: preview.isNewPairing
            ? 'Pasangkan Kunci Bendahara Baru?'
            : 'Konfirmasi Impor Snapshot #${preview.snapshotSeq}',
        message:
            'Sidik jari Ed25519 pengirim:\n${preview.signerFingerprint}\n\n'
            '${preview.isNewPairing ? "Pastikan sidik jari ini SAMA persis dengan yang ditampilkan di HP Bendahara!\n\n" : "Kunci cocok dengan perangkat Bendahara terpasang.\n\n"}'
            'Jumlah transaksi: ${preview.txCount}\n'
            'Uang Masuk: ${CurrencyFormatter.formatRupiah(preview.totalIncomeIdr)}\n'
            'Uang Keluar: ${CurrencyFormatter.formatRupiah(preview.totalExpenseIdr)}\n'
            'Saldo Kas: ${CurrencyFormatter.formatRupiah(preview.balanceIdr)}',
        confirmLabel: 'Terapkan Snapshot',
      );
      if (!confirmed || !mounted) {
        return;
      }

      await snapshotService.applyVerifiedSnapshot(preview);
      notifyFinanceDataChanged(ref);
      await _loadFingerprints();
      if (mounted) {
        showAppSnackBar(
          context,
          'Snapshot #${preview.snapshotSeq} berhasil diverifikasi & diterapkan.',
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        showAppSnackBar(context, e.message, isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final SessionState session = ref.watch(sessionControllerProvider);
    final AsyncValue<List<SnapshotImportRecord>> historyAsync =
        ref.watch(snapshotHistoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Cadangan & Snapshot')),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space16),
        children: <Widget>[
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(color: DesignTokens.brandGreen),
            ),

          // Identitas Kriptografis Ed25519
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'SIDIK JARI KUNCI ED25519',
                  style: DesignTokens.sectionLabel,
                ),
                const SizedBox(height: 8),
                if (session.roleMode.canWrite && _myFingerprint != null) ...<Widget>[
                  const Text(
                    'Kunci penanda tangan Bendahara (perangkat ini):',
                    style: DesignTokens.bodyMuted,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: SelectableText(
                          _myFingerprint!,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: DesignTokens.saldoGreen,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Salin sidik jari',
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: _myFingerprint!),
                          );
                          showAppSnackBar(context, 'Sidik jari disalin.');
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                      ),
                    ],
                  ),
                ] else if (!session.roleMode.canWrite) ...<Widget>[
                  Text(
                    _pairedFingerprint == null
                        ? 'Belum dipasangkan dengan perangkat Bendahara. Impor snapshot pertama untuk memasangkan.'
                        : 'Dipasangkan dengan Bendahara:\n$_pairedFingerprint',
                    style: DesignTokens.bodyMuted,
                  ),
                  if (_pairedFingerprint != null) ...<Widget>[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () async {
                        final bool ok = await showAppConfirmDialog(
                          context,
                          title: 'Lepas Pasangan Bendahara?',
                          message:
                              'Lakukan hanya jika Bendahara berganti perangkat resmi.',
                          confirmLabel: 'Lepas Pasangan',
                          isDestructive: true,
                        );
                        if (ok) {
                          await ref
                              .read(authServiceProvider)
                              .clearPairedTreasurerPublicKey();
                          await _loadFingerprints();
                        }
                      },
                      child: const Text('Reset pasangan kunci'),
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Snapshot Multi-Ponsel
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'PERTUKARAN SNAPSHOT ANTAR PONSEL',
                  style: DesignTokens.sectionLabel,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Tanpa server cloud: Bendahara mengekspor file .rtsnap terenkripsi & bertanda tangan digital Ed25519; Pengurus lain mengimpornya dalam mode Baca-Saja.',
                  style: DesignTokens.bodyMuted,
                ),
                const SizedBox(height: 14),
                if (session.roleMode.canWrite)
                  ElevatedButton.icon(
                    onPressed: _busy ? null : _exportSnapshot,
                    icon: const Icon(Icons.ios_share_rounded),
                    label: const Text('Buat Snapshot Bertanda Tangan (.rtsnap)'),
                  )
                else
                  ElevatedButton.icon(
                    onPressed: _busy ? null : _importSnapshot,
                    icon: const Icon(Icons.download_for_offline_outlined),
                    label: const Text('Impor Snapshot Bendahara (.rtsnap)'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Cadangan Penuh AES-256-GCM
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'CADANGAN & PEMULIHAN PENUH (.rtbak)',
                  style: DesignTokens.sectionLabel,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Terenkripsi AES-256-GCM dengan frasa sandi kuat (PBKDF2-HMAC-SHA256). Validasi menyeluruh dilakukan sebelum database aktif diganti.',
                  style: DesignTokens.bodyMuted,
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _exportBackup,
                  icon: const Icon(Icons.save_alt_rounded),
                  label: const Text('Ekspor Cadangan Terenkripsi'),
                ),
                if (session.roleMode.canWrite) ...<Widget>[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: DesignTokens.warningAmber,
                    ),
                    onPressed: _busy ? null : _restoreBackup,
                    icon: const Icon(Icons.restore_rounded),
                    label: const Text('Pulihkan dari File Cadangan'),
                  ),
                ],
              ],
            ),
          ),

          if (!session.roleMode.canWrite) ...<Widget>[
            const SizedBox(height: 12),
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'RIWAYAT IMPOR SNAPSHOT',
                    style: DesignTokens.sectionLabel,
                  ),
                  const SizedBox(height: 10),
                  historyAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (Object e, _) => Text('Gagal memuat: $e'),
                    data: (List<SnapshotImportRecord> records) {
                      if (records.isEmpty) {
                        return const Text(
                          'Belum ada snapshot yang diimpor.',
                          style: DesignTokens.bodyMuted,
                        );
                      }
                      return Column(
                        children: records
                            .map(
                              (SnapshotImportRecord r) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  'Snapshot #${r.snapshotSeq} (${r.txCount} transaksi)',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  'Saldo: ${CurrencyFormatter.formatRupiah(r.balanceIdr)} â€¢ ${DateWibFormatter.formatDisplayDateTimeWib(r.importedAtMs)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            )
                            .toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
