import '../../core/constants/app_constants.dart';

/// Ringkasan keuangan RT menggunakan integer 64-bit Rupiah penuh.
/// Rumus dokumen: SALDO = TOTAL UANG MASUK - TOTAL UANG KELUAR.
class FinanceSummary {
  const FinanceSummary({
    required this.totalIncomeIdr,
    required this.totalExpenseIdr,
    required this.activeTransactionCount,
    required this.voidedTransactionCount,
  });

  final int totalIncomeIdr;
  final int totalExpenseIdr;
  final int activeTransactionCount;
  final int voidedTransactionCount;

  int get balanceIdr => totalIncomeIdr - totalExpenseIdr;

  static const FinanceSummary empty = FinanceSummary(
    totalIncomeIdr: 0,
    totalExpenseIdr: 0,
    activeTransactionCount: 0,
    voidedTransactionCount: 0,
  );
}

class CategorySummaryItem {
  const CategorySummaryItem({
    required this.categoryId,
    required this.categoryName,
    required this.type,
    required this.totalIdr,
    required this.txCount,
  });

  final int categoryId;
  final String categoryName;
  final TransactionType type;
  final int totalIdr;
  final int txCount;
}
