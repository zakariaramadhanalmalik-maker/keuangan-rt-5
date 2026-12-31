import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/design_tokens.dart';
import '../../../core/utils/date_wib_formatter.dart';
import '../../../data/models/audit_log_entry.dart';
import '../../../data/repositories/audit_repository.dart';
import '../../../state/app_providers.dart';
import '../../widgets/section_card.dart';

class SecurityAuditScreen extends ConsumerStatefulWidget {
  const SecurityAuditScreen({super.key});

  @override
  ConsumerState<SecurityAuditScreen> createState() =>
      _SecurityAuditScreenState();
}

class _SecurityAuditScreenState extends ConsumerState<SecurityAuditScreen> {
  AuditChainVerificationResult? _verificationResult;
  bool _verifying = false;

  Future<void> _runVerification() async {
    setState(() => _verifying = true);
    try {
      final AuditRepository repo =
          await ref.read(auditRepositoryProvider.future);
      final AuditChainVerificationResult result = await repo.verifyChain();
      if (mounted) {
        setState(() => _verificationResult = result);
      }
    } finally {
      if (mounted) {
        setState(() => _verifying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<AuditLogEntry>> logsAsync =
        ref.watch(auditLogListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Audit & Integritas')),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space16),
        children: <Widget>[
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'VERIFIKASI RANTAI HASH SHA-256',
                  style: DesignTokens.sectionLabel,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Setiap pencatatan, koreksi, pembatalan, dan pemulihan terhubung melalui rantai hash SHA-256 pada tabel append-only audit_log.',
                  style: DesignTokens.bodyMuted,
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _verifying ? null : _runVerification,
                  icon: _verifying
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.security_rounded),
                  label: const Text('Periksa Keutuhan Log Audit'),
                ),
                if (_verificationResult != null) ...<Widget>[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _verificationResult!.isValid
                          ? DesignTokens.greenSoftBg
                          : DesignTokens.redSoftBg,
                      borderRadius:
                          BorderRadius.circular(DesignTokens.radiusSmall),
                      border: Border.all(
                        color: _verificationResult!.isValid
                            ? DesignTokens.greenBorder
                            : DesignTokens.redBorder,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              _verificationResult!.isValid
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.error_outline_rounded,
                              color: _verificationResult!.isValid
                                  ? DesignTokens.brandGreen
                                  : DesignTokens.expenseRed,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _verificationResult!.isValid
                                    ? 'Integritas Valid'
                                    : 'Peringatan Integritas!',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _verificationResult!.isValid
                                      ? DesignTokens.brandGreen
                                      : DesignTokens.expenseRed,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _verificationResult!.message,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Head hash: ${_verificationResult!.headHash.substring(0, 16)}...',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            color: DesignTokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'RIWAYAT AUDIT TERBARU',
                  style: DesignTokens.sectionLabel,
                ),
                const SizedBox(height: 10),
                logsAsync.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(
                      color: DesignTokens.brandGreen,
                    ),
                  ),
                  error: (Object e, _) => Text('Gagal memuat log audit: $e'),
                  data: (List<AuditLogEntry> entries) {
                    if (entries.isEmpty) {
                      return const Text(
                        'Belum ada aktivitas audit yang tercatat.',
                        style: DesignTokens.bodyMuted,
                      );
                    }
                    return Column(
                      children: <Widget>[
                        for (int i = 0; i < entries.length; i++) ...<Widget>[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: Text(
                              '#${entries[i].seq} • ${entries[i].action} (${entries[i].actorRole})',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${DateWibFormatter.formatDisplayDateTimeWib(entries[i].timestampMs)}\nHash: ${entries[i].entryHash.substring(0, 20)}...',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                          if (i < entries.length - 1) const Divider(),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
