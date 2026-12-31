import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/design_tokens.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_wib_formatter.dart';
import '../../data/models/finance_transaction.dart';
import 'status_badge.dart';

class TransactionListTile extends StatelessWidget {
  const TransactionListTile({
    super.key,
    required this.transaction,
    this.onTap,
  });

  final FinanceTransaction transaction;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool isIncome = transaction.type == TransactionType.income;
    final bool isVoided = transaction.isVoided;
    final Color accentColor = isVoided
        ? DesignTokens.textMuted
        : (isIncome ? DesignTokens.brandGreen : DesignTokens.expenseRed);
    final Color iconBg = isVoided
        ? DesignTokens.disabledBg
        : (isIncome ? DesignTokens.greenSoftBg : DesignTokens.redSoftBg);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(DesignTokens.radiusMedium),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconBg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isIncome
                    ? Icons.arrow_downward_rounded
                    : Icons.arrow_upward_rounded,
                size: 19,
                color: accentColor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    transaction.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isVoided
                          ? DesignTokens.textMuted
                          : DesignTokens.textPrimary,
                      decoration:
                          isVoided ? TextDecoration.lineThrough : TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        '${DateWibFormatter.formatDisplayDate(transaction.txDate)} • ${transaction.categoryName}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: DesignTokens.textMuted,
                        ),
                      ),
                      if (isVoided)
                        const StatusBadge(
                          label: 'Dibatalkan',
                          backgroundColor: DesignTokens.disabledBg,
                          textColor: DesignTokens.textMuted,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  '${isIncome ? "+" : "-"} ${CurrencyFormatter.formatRupiah(transaction.amountIdr)}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                    decoration:
                        isVoided ? TextDecoration.lineThrough : TextDecoration.none,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                Text(
                  transaction.type.label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: DesignTokens.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
