import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_wib_formatter.dart';
import '../../../core/utils/input_validators.dart';
import '../../../data/models/finance_transaction.dart';
import '../../../data/repositories/finance_repository.dart';
import '../../../state/app_providers.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/section_card.dart';
import '../../widgets/status_badge.dart';
import 'transaction_form_screen.dart';

class TransactionDetailScreen extends ConsumerStatefulWidget {
  const TransactionDetailScreen({super.key, required this.transactionId});

  final String transactionId;

  @override
  ConsumerState<TransactionDetailScreen> createState() =>
      _TransactionDetailScreenState();
}

class _TransactionDetailScreenState
    extends ConsumerState<TransactionDetailScreen> {
  Future<void> _promptVoid(FinanceTransaction tx) async {
    final TextEditingController reasonCtrl = TextEditingController();
    final String? confirmedReason = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) {
        String? errorText;
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setLocalState) {
            return AlertDialog(
              backgroundColor: DesignTokens.pureWhite,
              title: const Text(
                'Batalkan Transaksi (Void)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Demi jejak audit keuangan, transaksi tidak dihapus permanen melainkan ditandai Dibatalkan dan tidak dihitung ke saldo.',
                    style: DesignTokens.bodyMuted,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Alasan pembatalan (wajib)',
                      hintText: 'Contoh: Transaksi tercatat ganda',
                      errorText: errorText,
                    ),
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: DesignTokens.expenseRed,
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () {
                    try {
                      final String valid =
                          InputValidators.validateVoidReason(reasonCtrl.text);
                      Navigator.of(ctx).pop(valid);
                    } on ValidationException catch (e) {
                      setLocalState(() => errorText = e.message);
                    }
                  },
                  child: const Text('Ya, Batalkan'),
                ),
              ],
            );
          },
        );
      },
    );

    reasonCtrl.dispose();
    if (confirmedReason == null || !mounted) {
      return;
    }

    try {
      final FinanceRepository repo =
          await ref.read(financeRepositoryProvider.future);
      await repo.voidTransaction(txId: tx.id, reason: confirmedReason);
      notifyFinanceDataChanged(ref);
      if (mounted) {
        showAppSnackBar(context, 'Transaksi berhasil dibatalkan dan dicatat di log audit.');
        setState(() {});
      }
    } on AppException catch (e) {
      if (mounted) {
        showAppSnackBar(context, e.message, isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final SessionState session = ref.watch(sessionControllerProvider);
    ref.watch(dataRefreshTickProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Detail Transaksi')),
      body: FutureBuilder<FinanceTransaction?>(
        future: ref.read(financeRepositoryProvider.future).then(
              (FinanceRepository r) => r.getTransactionById(widget.transactionId),
            ),
        builder: (
          BuildContext context,
          AsyncSnapshot<FinanceTransaction?> snap,
        ) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: DesignTokens.brandGreen),
            );
          }
          final FinanceTransaction? tx = snap.data;
          if (tx == null) {
            return const Center(child: Text('Transaksi tidak ditemukan.'));
          }

          final bool isIncome = tx.type == TransactionType.income;
          final bool canModify = session.roleMode.canWrite && tx.isActive;

          return ListView(
            padding: const EdgeInsets.all(DesignTokens.space16),
            children: <Widget>[
              SectionCard(
                padding: const EdgeInsets.all(DesignTokens.space20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        StatusBadge(
                          label: tx.type.label,
                          backgroundColor: isIncome
                              ? DesignTokens.greenSoftBg
                              : DesignTokens.redSoftBg,
                          textColor: isIncome
                              ? DesignTokens.brandGreen
                              : DesignTokens.expenseRed,
                        ),
                        StatusBadge(
                          label: tx.status.label,
                          backgroundColor: tx.isActive
                              ? DesignTokens.infoSoftBg
                              : DesignTokens.disabledBg,
                          textColor: tx.isActive
                              ? DesignTokens.infoSlate
                              : DesignTokens.textMuted,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      CurrencyFormatter.formatRupiah(tx.amountIdr),
                      style: DesignTokens.saldoDisplay.copyWith(
                        fontSize: 28,
                        color: tx.isVoided
                            ? DesignTokens.textMuted
                            : (isIncome
                                ? DesignTokens.saldoGreen
                                : DesignTokens.expenseRed),
                        decoration: tx.isVoided
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 12),
                    _detailRow('Keterangan', tx.description),
                    _detailRow('Kategori', tx.categoryName),
                    _detailRow(
                      'Tanggal Transaksi',
                      DateWibFormatter.formatDisplayDate(tx.txDate),
                    ),
                    _detailRow(
                      'Waktu Pencatatan',
                      DateWibFormatter.formatDisplayDateTimeWib(tx.createdAtMs),
                    ),
                    _detailRow('ID Transaksi', tx.id),
                    if (tx.replacesTxId != null)
                      _detailRow('Mengoreksi ID', tx.replacesTxId!),
                    if (tx.voidReason != null)
                      _detailRow('Alasan Batal/Koreksi', tx.voidReason!),
                  ],
                ),
              ),
              if (canModify) ...<Widget>[
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () async {
                    final bool? updated = await Navigator.of(context).push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (_) => TransactionFormScreen(
                          initialType: tx.type,
                          correctionTarget: tx,
                        ),
                      ),
                    );
                  if (updated == true && context.mounted) {
                    Navigator.of(context).pop();
                    }
                  },
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('Koreksi Transaksi (Jurnal Pengganti)'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: DesignTokens.expenseRed,
                    side: const BorderSide(color: DesignTokens.redBorder),
                  ),
                  onPressed: () => _promptVoid(tx),
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Batalkan Transaksi (Void)'),
                ),
              ] else if (!session.roleMode.canWrite) ...<Widget>[
                const SizedBox(height: 16),
                const SectionCard(
                  backgroundColor: DesignTokens.warningSoftBg,
                  borderColor: DesignTokens.warningSoftBg,
                  child: Text(
                    'Mode Baca-Saja aktif: detail hanya dapat diperiksa tanpa mengubah catatan.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: DesignTokens.warningAmber,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: DesignTokens.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            value,
            style: DesignTokens.bodyText,
          ),
        ],
      ),
    );
  }
}
