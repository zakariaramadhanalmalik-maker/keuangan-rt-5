import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_wib_formatter.dart';
import '../../../data/models/finance_summary.dart';
import '../../../data/models/finance_transaction.dart';
import '../../../data/repositories/finance_repository.dart';
import '../../../services/report_export_service.dart';
import '../../../state/app_providers.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/section_card.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

enum _ExportFormat { pdf, csv, excel }

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  bool _allTime = true;
  late int _selectedYear;
  late int _selectedMonth;
  bool _includeVoided = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    final DateTime nowWib = DateWibFormatter.nowWibComponents();
    _selectedYear = nowWib.year;
    _selectedMonth = nowWib.month;
  }

  String? get _startDate {
    if (_allTime) {
      return null;
    }
    return '$_selectedYear-${_selectedMonth.toString().padLeft(2, '0')}-01';
  }

  String? get _endDate {
    if (_allTime) {
      return null;
    }
    final DateTime lastDay = DateTime(_selectedYear, _selectedMonth + 1, 0);
    return '$_selectedYear-${_selectedMonth.toString().padLeft(2, '0')}-${lastDay.day.toString().padLeft(2, '0')}';
  }

  String get _periodLabel {
    if (_allTime) {
      return 'Semua Periode';
    }
    return DateWibFormatter.formatMonthYear(_selectedYear, _selectedMonth);
  }

  Future<void> _handleExport(_ExportFormat format) async {
    final String formatName = switch (format) {
      _ExportFormat.pdf => 'PDF',
      _ExportFormat.csv => 'CSV',
      _ExportFormat.excel => 'Excel (.xlsx)',
    };

    final bool confirmed = await showAppConfirmDialog(
      context,
      title: 'Peringatan Keamanan Laporan $formatName',
      message:
          'File laporan $formatName TIDAK terenkripsi agar dapat langsung dibaca oleh pengurus dan warga. Pastikan Anda hanya membagikannya kepada pihak RT yang berwenang. Lanjutkan ekspor?',
      confirmLabel: 'Ya, Ekspor & Bagikan',
    );
    if (!confirmed || !mounted) {
      return;
    }

    setState(() => _exporting = true);
    try {
      final FinanceRepository repo =
          await ref.read(financeRepositoryProvider.future);
      final FinanceSummary summary =
          await repo.getSummary(startDate: _startDate, endDate: _endDate);
      final List<CategorySummaryItem> breakdown = await repo
          .getCategoryBreakdown(startDate: _startDate, endDate: _endDate);
      final List<FinanceTransaction> transactions = await repo.listTransactions(
        filter: TransactionFilter(
          startDate: _startDate,
          endDate: _endDate,
          includeVoided: _includeVoided,
        ),
        ascending: true,
      );

      final ReportExportService exporter =
          ref.read(reportExportServiceProvider);
      final File file;
      switch (format) {
        case _ExportFormat.pdf:
          file = await exporter.buildPdfReport(
            summary: summary,
            breakdown: breakdown,
            transactions: transactions,
            periodLabel: _periodLabel,
            includeVoided: _includeVoided,
          );
          break;
        case _ExportFormat.csv:
          file = await exporter.buildCsvReport(transactions: transactions);
          break;
        case _ExportFormat.excel:
          file = await exporter.buildExcelReport(
            summary: summary,
            breakdown: breakdown,
            transactions: transactions,
            periodLabel: _periodLabel,
          );
          break;
      }

      await exporter.shareFile(
        file,
        subject: 'Laporan Keuangan ${AppConstants.rtRwLabel} - $_periodLabel',
        text:
            'Laporan Keuangan ${AppConstants.rtRwLabel} (${AppConstants.locationLabel}) periode $_periodLabel.',
      );
      if (mounted) {
        showAppSnackBar(context, 'Laporan $formatName siap dibagikan.');
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Gagal membuat laporan $formatName: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  void _shiftMonth(int delta) {
    final DateTime shifted = DateTime(_selectedYear, _selectedMonth + delta, 1);
    setState(() {
      _selectedYear = shifted.year;
      _selectedMonth = shifted.month;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRefreshTickProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Laporan Keuangan')),
      body: FutureBuilder<_ReportViewData>(
        future: _loadReportData(),
        builder: (
          BuildContext context,
          AsyncSnapshot<_ReportViewData> snap,
        ) {
          return ListView(
            padding: const EdgeInsets.all(DesignTokens.space16),
            children: <Widget>[
              // Filter Periode
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text('PERIODE LAPORAN', style: DesignTokens.sectionLabel),
                    const SizedBox(height: 10),
                    SegmentedButton<bool>(
                      segments: const <ButtonSegment<bool>>[
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('Semua Waktu'),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Per Bulan'),
                        ),
                      ],
                      selected: <bool>{_allTime},
                      onSelectionChanged: (Set<bool> s) {
                        setState(() => _allTime = s.first);
                      },
                    ),
                    if (!_allTime) ...<Widget>[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          IconButton(
                            onPressed: () => _shiftMonth(-1),
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                          Text(
                            _periodLabel,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          IconButton(
                            onPressed: () => _shiftMonth(1),
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    SwitchListTile(
                      value: _includeVoided,
                      onChanged: (bool v) => setState(() => _includeVoided = v),
                      contentPadding: EdgeInsets.zero,
                      activeColor: DesignTokens.brandGreen,
                      title: const Text(
                        'Sertakan transaksi dibatalkan pada ekspor',
                        style: TextStyle(fontSize: 13.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (snap.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: DesignTokens.brandGreen,
                    ),
                  ),
                )
              else if (snap.hasError)
                SectionCard(
                  child: Text(
                    'Gagal memuat rekap laporan: ${snap.error}',
                    style: const TextStyle(color: DesignTokens.expenseRed),
                  ),
                )
              else if (snap.hasData) ...<Widget>[
                _buildSummaryCard(snap.data!.summary),
                const SizedBox(height: 12),
                _buildBreakdownCard(
                  'REKAP UANG MASUK',
                  snap.data!.breakdown
                      .where((CategorySummaryItem c) =>
                          c.type == TransactionType.income)
                      .toList(),
                  DesignTokens.saldoGreen,
                ),
                const SizedBox(height: 12),
                _buildBreakdownCard(
                  'REKAP UANG KELUAR',
                  snap.data!.breakdown
                      .where((CategorySummaryItem c) =>
                          c.type == TransactionType.expense)
                      .toList(),
                  DesignTokens.expenseRed,
                ),
              ],

              const SizedBox(height: 12),

              // Tombol Ekspor PDF / CSV / Excel
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Text(
                      'EKSPOR & BAGIKAN LAPORAN',
                      style: DesignTokens.sectionLabel,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Bagikan langsung ke grup WhatsApp pengurus atau simpan di perangkat. File laporan tidak terenkripsi.',
                      style: DesignTokens.bodyMuted,
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed:
                          _exporting ? null : () => _handleExport(_ExportFormat.pdf),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Cetak / Bagikan PDF'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _exporting
                                ? null
                                : () => _handleExport(_ExportFormat.excel),
                            icon: const Icon(Icons.table_chart_outlined),
                            label: const Text('Excel'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _exporting
                                ? null
                                : () => _handleExport(_ExportFormat.csv),
                            icon: const Icon(Icons.text_snippet_outlined),
                            label: const Text('CSV'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Future<_ReportViewData> _loadReportData() async {
    final FinanceRepository repo =
        await ref.read(financeRepositoryProvider.future);
    final FinanceSummary summary =
        await repo.getSummary(startDate: _startDate, endDate: _endDate);
    final List<CategorySummaryItem> breakdown = await repo
        .getCategoryBreakdown(startDate: _startDate, endDate: _endDate);
    return _ReportViewData(summary: summary, breakdown: breakdown);
  }

  Widget _buildSummaryCard(FinanceSummary summary) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('RINGKASAN KEUANGAN', style: DesignTokens.sectionLabel),
          const SizedBox(height: 12),
          _row(
            'Total Uang Masuk',
            CurrencyFormatter.formatRupiah(summary.totalIncomeIdr),
            DesignTokens.saldoGreen,
          ),
          const SizedBox(height: 8),
          _row(
            'Total Uang Keluar',
            CurrencyFormatter.formatRupiah(summary.totalExpenseIdr),
            DesignTokens.expenseRed,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(),
          ),
          _row(
            'Saldo Kas (Masuk - Keluar)',
            CurrencyFormatter.formatRupiah(summary.balanceIdr),
            summary.balanceIdr < 0
                ? DesignTokens.expenseRed
                : DesignTokens.saldoGreen,
            bold: true,
          ),
          const SizedBox(height: 6),
          Text(
            '${summary.activeTransactionCount} transaksi aktif • ${summary.voidedTransactionCount} dibatalkan',
            style: const TextStyle(fontSize: 12, color: DesignTokens.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildBreakdownCard(
    String title,
    List<CategorySummaryItem> items,
    Color amountColor,
  ) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: DesignTokens.sectionLabel),
          const SizedBox(height: 10),
          for (int i = 0; i < items.length; i++) ...<Widget>[
            _row(
              '${items[i].categoryName} (${items[i].txCount})',
              CurrencyFormatter.formatRupiah(items[i].totalIdr),
              amountColor,
            ),
            if (i < items.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, String value, Color valueColor, {bool bold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: DesignTokens.textPrimary,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 16 : 13.5,
            fontWeight: FontWeight.w700,
            color: valueColor,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ReportViewData {
  const _ReportViewData({required this.summary, required this.breakdown});

  final FinanceSummary summary;
  final List<CategorySummaryItem> breakdown;
}
