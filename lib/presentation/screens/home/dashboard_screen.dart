import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/models/finance_summary.dart';
import '../../../data/models/finance_transaction.dart';
import '../../../state/app_providers.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/section_card.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/transaction_list_tile.dart';
import '../transactions/transaction_detail_screen.dart';
import '../transactions/transaction_form_screen.dart';

/// Halaman Beranda yang menerjemahkan tata letak `CONTOH TAMPILAN APLIKASI.jpeg`
/// secara setia untuk layar ponsel Android.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({
    super.key,
    required this.onOpenHistoryTab,
  });

  final VoidCallback onOpenHistoryTab;

  void _openTransactionForm(
    BuildContext context,
    WidgetRef ref,
    TransactionType type,
  ) {
    final SessionState session = ref.read(sessionControllerProvider);
    if (!session.roleMode.canWrite) {
      showAppSnackBar(
        context,
        'Mode Baca-Saja aktif. Hanya Bendahara yang dapat mencatat transaksi.',
        isError: true,
      );
      return;
    }

    Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TransactionFormScreen(initialType: type),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SessionState session = ref.watch(sessionControllerProvider);
    final AsyncValue<FinanceSummary> summaryAsync =
        ref.watch(financeSummaryProvider);
    final AsyncValue<List<FinanceTransaction>> recentAsync =
        ref.watch(recentTransactionsProvider);

    return Scaffold(
      backgroundColor: DesignTokens.pageBackground,
      body: SafeArea(
        child: RefreshIndicator(
          color: DesignTokens.brandGreen,
          onRefresh: () async {
            notifyFinanceDataChanged(ref);
            await ref.read(financeSummaryProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.all(DesignTokens.space16),
            children: <Widget>[
              // Kontainer utama sesuai struktur kartu besar pada referensi visual
              SectionCard(
                padding: const EdgeInsets.all(DesignTokens.space20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Header identitas RT/RW
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                AppConstants.appTitle,
                                style: DesignTokens.appBrandTitle,
                              ),
                              SizedBox(height: 2),
                              Text(
                                AppConstants.rtRwLabel,
                                style: DesignTokens.rtRwTitle,
                              ),
                              Text(
                                AppConstants.locationLabel,
                                style: DesignTokens.locationSubtitle,
                              ),
                            ],
                          ),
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
                          icon: session.roleMode.canWrite
                              ? Icons.verified_user_outlined
                              : Icons.visibility_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: DesignTokens.space16),
                    const Divider(),
                    const SizedBox(height: DesignTokens.space16),

                    // Saldo Kas Saat Ini + Uang Masuk / Uang Keluar
                    summaryAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: DesignTokens.brandGreen,
                          ),
                        ),
                      ),
                      error: (Object err, _) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Gagal memuat ringkasan kas: $err',
                          style: const TextStyle(color: DesignTokens.expenseRed),
                        ),
                      ),
                      data: (FinanceSummary summary) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text(
                            'SALDO KAS SAAT INI',
                            style: DesignTokens.captionUppercase,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            CurrencyFormatter.formatRupiah(summary.balanceIdr),
                            style: DesignTokens.saldoDisplay.copyWith(
                              color: summary.balanceIdr < 0
                                  ? DesignTokens.expenseRed
                                  : DesignTokens.saldoGreen,
                            ),
                          ),
                          const SizedBox(height: DesignTokens.space16),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: _SummaryColumn(
                                  icon: Icons.arrow_circle_down_outlined,
                                  iconColor: DesignTokens.brandGreen,
                                  label: 'UANG MASUK',
                                  amount: summary.totalIncomeIdr,
                                  amountColor: DesignTokens.saldoGreen,
                                ),
                              ),
                              const SizedBox(width: DesignTokens.space12),
                              Expanded(
                                child: _SummaryColumn(
                                  icon: Icons.arrow_circle_up_outlined,
                                  iconColor: DesignTokens.expenseRedAccent,
                                  label: 'UANG KELUAR',
                                  amount: summary.totalExpenseIdr,
                                  amountColor: DesignTokens.expenseRed,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: DesignTokens.space20),
                    const Divider(),
                    const SizedBox(height: DesignTokens.space16),

                    // MENU UTAMA — dua tombol kartu berdampingan
                    const Text('MENU UTAMA', style: DesignTokens.sectionLabel),
                    const SizedBox(height: DesignTokens.space12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _QuickActionCard(
                            icon: Icons.add_circle_outline_rounded,
                            iconColor: session.roleMode.canWrite
                                ? DesignTokens.brandGreen
                                : DesignTokens.disabledText,
                            title: 'Uang Masuk',
                            subtitle: session.roleMode.canWrite
                                ? 'Catat pemasukan'
                                : 'Mode baca-saja',
                            enabled: session.roleMode.canWrite,
                            onTap: () => _openTransactionForm(
                              context,
                              ref,
                              TransactionType.income,
                            ),
                          ),
                        ),
                        const SizedBox(width: DesignTokens.space12),
                        Expanded(
                          child: _QuickActionCard(
                            icon: Icons.remove_circle_outline_rounded,
                            iconColor: session.roleMode.canWrite
                                ? DesignTokens.expenseRedAccent
                                : DesignTokens.disabledText,
                            title: 'Uang Keluar',
                            subtitle: session.roleMode.canWrite
                                ? 'Catat pengeluaran'
                                : 'Mode baca-saja',
                            enabled: session.roleMode.canWrite,
                            onTap: () => _openTransactionForm(
                              context,
                              ref,
                              TransactionType.expense,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: DesignTokens.space16),

                    // RIWAYAT TRANSAKSI — kartu bawah dengan badge "Terbaru"
                    Container(
                      padding: const EdgeInsets.all(DesignTokens.space16),
                      decoration: BoxDecoration(
                        color: DesignTokens.pureWhite,
                        borderRadius:
                            BorderRadius.circular(DesignTokens.radiusMedium),
                        border: Border.all(color: DesignTokens.borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              const Text(
                                'RIWAYAT TRANSAKSI',
                                style: DesignTokens.sectionLabel,
                              ),
                              const StatusBadge(label: 'Terbaru'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          recentAsync.when(
                            loading: () => const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: DesignTokens.brandGreen,
                                ),
                              ),
                            ),
                            error: (Object err, _) => Text(
                              'Gagal memuat riwayat: $err',
                              style: const TextStyle(
                                fontSize: 13,
                                color: DesignTokens.expenseRed,
                              ),
                            ),
                            data: (List<FinanceTransaction> items) {
                              if (items.isEmpty) {
                                return const EmptyStateCard(
                                  message: 'Belum ada transaksi.',
                                );
                              }
                              return Column(
                                children: <Widget>[
                                  for (int i = 0; i < items.length; i++) ...<Widget>[
                                    TransactionListTile(
                                      transaction: items[i],
                                      onTap: () {
                                        Navigator.of(context).push<void>(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                TransactionDetailScreen(
                                              transactionId: items[i].id,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    if (i < items.length - 1) const Divider(),
                                  ],
                                  const SizedBox(height: 4),
                                  TextButton(
                                    onPressed: onOpenHistoryTab,
                                    child: const Text(
                                      'Lihat semua riwayat',
                                      style: TextStyle(
                                        color: DesignTokens.brandGreen,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Tersimpan lokal & terenkripsi AES-256 • Offline-first',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: DesignTokens.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryColumn extends StatelessWidget {
  const _SummaryColumn({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.amount,
    required this.amountColor,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final int amount;
  final Color amountColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, color: iconColor, size: 22),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: DesignTokens.textPrimary,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          CurrencyFormatter.formatRupiah(amount),
          style: DesignTokens.summaryAmount.copyWith(color: amountColor),
        ),
      ],
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled ? DesignTokens.pureWhite : DesignTokens.disabledBg,
      borderRadius: BorderRadius.circular(DesignTokens.radiusMedium),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.radiusMedium),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMedium),
            border: Border.all(color: DesignTokens.borderSubtle),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, color: iconColor, size: 28),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: enabled
                      ? DesignTokens.textPrimary
                      : DesignTokens.disabledText,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: DesignTokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
