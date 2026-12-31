import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/currency_formatter.dart';
import '../core/utils/date_wib_formatter.dart';
import '../core/utils/input_validators.dart';
import '../data/models/finance_summary.dart';
import '../data/models/finance_transaction.dart';

/// Layanan pembuatan laporan PDF, CSV, dan Excel (.xlsx) offline
/// siap dibagikan melalui Share Sheet Android (mis. WhatsApp).
class ReportExportService {
  const ReportExportService();

  Future<File> buildPdfReport({
    required FinanceSummary summary,
    required List<CategorySummaryItem> breakdown,
    required List<FinanceTransaction> transactions,
    required String periodLabel,
    bool includeVoided = false,
  }) async {
    final pw.Document doc = pw.Document(
      title: 'Laporan Keuangan ${AppConstants.rtRwLabel}',
      author: '${AppConstants.rtRwLabel} ${AppConstants.locationLabel}',
    );

    final String printedAtWib =
        DateWibFormatter.formatDisplayDateTimeWib(DateWibFormatter.nowEpochMs());

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (pw.Context ctx) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(
            'Dicetak $printedAtWib • Halaman ${ctx.pageNumber} dari ${ctx.pagesCount} • File ini tidak terenkripsi',
            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
          ),
        ),
        build: (pw.Context ctx) => <pw.Widget>[
          // Header
          pw.Text(
            'SISTEM KEUANGAN RT',
            style: pw.TextStyle(
              fontSize: 18,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#2E7D32'),
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            '${AppConstants.rtRwLabel} — ${AppConstants.locationLabel}',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            'Periode Laporan: $periodLabel',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800),
          ),
          pw.SizedBox(height: 12),
          pw.Divider(color: PdfColors.grey400),
          pw.SizedBox(height: 10),

          // Ringkasan Keuangan (sesuai Bab 1 & 5 dokumen)
          pw.Text(
            '1. Ringkasan Keuangan',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: const <String>['Komponen', 'Nominal'],
            data: <List<String>>[
              <String>[
                'Total Uang Masuk',
                CurrencyFormatter.formatRupiah(summary.totalIncomeIdr),
              ],
              <String>[
                'Total Uang Keluar',
                CurrencyFormatter.formatRupiah(summary.totalExpenseIdr),
              ],
              <String>[
                'Saldo Kas (Masuk - Keluar)',
                CurrencyFormatter.formatRupiah(summary.balanceIdr),
              ],
            ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
              fontSize: 10,
            ),
            headerDecoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#2E7D32'),
            ),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignments: const <int, pw.Alignment>{
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerRight,
            },
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
          ),
          pw.SizedBox(height: 14),

          // Rekap per kategori (sesuai Bab 3 & 4 dokumen)
          pw.Text(
            '2. Rekap per Kategori',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: const <String>['Jenis', 'Kategori', 'Jumlah Transaksi', 'Total'],
            data: breakdown
                .map(
                  (CategorySummaryItem item) => <String>[
                    item.type.label,
                    item.categoryName,
                    item.txCount.toString(),
                    CurrencyFormatter.formatRupiah(item.totalIdr),
                  ],
                )
                .toList(),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9.5,
            ),
            headerDecoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#ECF0F3'),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            cellAlignments: const <int, pw.Alignment>{
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.center,
              3: pw.Alignment.centerRight,
            },
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
          ),
          pw.SizedBox(height: 14),

          // Riwayat Transaksi (sesuai Bab 8 dokumen: No., Tanggal, Keterangan, Jenis, Nominal)
          pw.Text(
            '3. Riwayat Transaksi${includeVoided ? " (Termasuk Dibatalkan)" : ""}',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (transactions.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
              ),
              child: pw.Text(
                'Belum ada transaksi pada periode ini.',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              headers: includeVoided
                  ? const <String>[
                      'No.',
                      'Tanggal',
                      'Keterangan',
                      'Jenis',
                      'Nominal',
                      'Status',
                    ]
                  : const <String>[
                      'No.',
                      'Tanggal',
                      'Keterangan',
                      'Jenis',
                      'Nominal',
                    ],
              data: List<List<String>>.generate(transactions.length, (int i) {
                final FinanceTransaction tx = transactions[i];
                final List<String> row = <String>[
                  (i + 1).toString(),
                  DateWibFormatter.formatDisplayDate(tx.txDate),
                  '${tx.description} (${tx.categoryName})',
                  tx.type.label,
                  CurrencyFormatter.formatRupiah(tx.amountIdr),
                ];
                if (includeVoided) {
                  row.add(tx.status.label);
                }
                return row;
              }),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 9,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#225922'),
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.8),
              cellAlignments: const <int, pw.Alignment>{
                0: pw.Alignment.center,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerLeft,
                3: pw.Alignment.centerLeft,
                4: pw.Alignment.centerRight,
                5: pw.Alignment.center,
              },
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Prinsip pencatatan: sederhana, transparan, dan mudah diperiksa oleh pengurus RT.',
            style: pw.TextStyle(
              fontSize: 9,
              fontStyle: pw.FontStyle.italic,
              color: PdfColors.grey700,
            ),
          ),
        ],
      ),
    );

    final Uint8List pdfBytes = await doc.save();
    return _writeTempFile(
      fileName: 'Laporan_Keuangan_RT005_${DateWibFormatter.fileTimestampNow()}.pdf',
      bytes: pdfBytes,
    );
  }

  Future<File> buildCsvReport({
    required List<FinanceTransaction> transactions,
  }) async {
    final List<List<Object>> rows = <List<Object>>[
      <Object>[
        'No',
        'Tanggal',
        'Keterangan',
        'Kategori',
        'Jenis',
        'Nominal_IDR',
        'Status',
        'Alasan_Batal',
      ],
    ];

    for (int i = 0; i < transactions.length; i++) {
      final FinanceTransaction tx = transactions[i];
      rows.add(<Object>[
        i + 1,
        tx.txDate,
        InputValidators.sanitizeCsvCell(tx.description),
        InputValidators.sanitizeCsvCell(tx.categoryName),
        tx.type.label,
        tx.amountIdr,
        tx.status.label,
        InputValidators.sanitizeCsvCell(tx.voidReason ?? ''),
      ]);
    }

    // Tambahkan UTF-8 BOM agar Excel Windows menampilkan karakter secara benar
    final String csvContent = const ListToCsvConverter().convert(rows);
    final List<int> bomUtf8 = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(csvContent)];
    return _writeTempFile(
      fileName: 'Laporan_Keuangan_RT005_${DateWibFormatter.fileTimestampNow()}.csv',
      bytes: Uint8List.fromList(bomUtf8),
    );
  }

  Future<File> buildExcelReport({
    required FinanceSummary summary,
    required List<CategorySummaryItem> breakdown,
    required List<FinanceTransaction> transactions,
    required String periodLabel,
  }) async {
    final Excel excel = Excel.createExcel();
    final String defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, 'Ringkasan');

    final Sheet summarySheet = excel['Ringkasan'];
    summarySheet.appendRow(<CellValue>[
      TextCellValue('SISTEM KEUANGAN RT - ${AppConstants.rtRwLabel}'),
    ]);
    summarySheet.appendRow(<CellValue>[
      TextCellValue(AppConstants.locationLabel),
    ]);
    summarySheet.appendRow(<CellValue>[
      TextCellValue('Periode: $periodLabel'),
    ]);
    summarySheet.appendRow(<CellValue>[TextCellValue('')]);
    summarySheet.appendRow(<CellValue>[
      TextCellValue('Komponen'),
      TextCellValue('Nominal (Rp)'),
    ]);
    summarySheet.appendRow(<CellValue>[
      TextCellValue('Total Uang Masuk'),
      IntCellValue(summary.totalIncomeIdr),
    ]);
    summarySheet.appendRow(<CellValue>[
      TextCellValue('Total Uang Keluar'),
      IntCellValue(summary.totalExpenseIdr),
    ]);
    summarySheet.appendRow(<CellValue>[
      TextCellValue('Saldo Kas'),
      IntCellValue(summary.balanceIdr),
    ]);
    summarySheet.appendRow(<CellValue>[TextCellValue('')]);
    summarySheet.appendRow(<CellValue>[
      TextCellValue('Jenis'),
      TextCellValue('Kategori'),
      TextCellValue('Jumlah Transaksi'),
      TextCellValue('Total (Rp)'),
    ]);
    for (final CategorySummaryItem item in breakdown) {
      summarySheet.appendRow(<CellValue>[
        TextCellValue(item.type.label),
        TextCellValue(item.categoryName),
        IntCellValue(item.txCount),
        IntCellValue(item.totalIdr),
      ]);
    }

    final Sheet txSheet = excel['Riwayat Transaksi'];
    txSheet.appendRow(<CellValue>[
      TextCellValue('No'),
      TextCellValue('Tanggal'),
      TextCellValue('Keterangan'),
      TextCellValue('Kategori'),
      TextCellValue('Jenis'),
      TextCellValue('Nominal (Rp)'),
      TextCellValue('Status'),
      TextCellValue('Alasan Batal'),
    ]);
    for (int i = 0; i < transactions.length; i++) {
      final FinanceTransaction tx = transactions[i];
      txSheet.appendRow(<CellValue>[
        IntCellValue(i + 1),
        TextCellValue(tx.txDate),
        TextCellValue(tx.description),
        TextCellValue(tx.categoryName),
        TextCellValue(tx.type.label),
        IntCellValue(tx.amountIdr),
        TextCellValue(tx.status.label),
        TextCellValue(tx.voidReason ?? ''),
      ]);
    }

    final List<int>? encoded = excel.encode();
    if (encoded == null) {
      throw StateError('Gagal membuat file Excel.');
    }

    return _writeTempFile(
      fileName: 'Laporan_Keuangan_RT005_${DateWibFormatter.fileTimestampNow()}.xlsx',
      bytes: Uint8List.fromList(encoded),
    );
  }

  Future<void> shareFile(File file, {String? subject, String? text}) async {
    await Share.shareXFiles(
      <XFile>[XFile(file.path)],
      subject: subject,
      text: text,
    );
  }

  Future<File> writeExportBytes({
    required String fileName,
    required Uint8List bytes,
  }) =>
      _writeTempFile(fileName: fileName, bytes: bytes);

  Future<File> _writeTempFile({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final Directory dir = await getTemporaryDirectory();
    final String exportDirPath = p.join(dir.path, 'exports_rt005');
    final Directory exportDir = Directory(exportDirPath);
    if (!exportDir.existsSync()) {
      exportDir.createSync(recursive: true);
    }
    final File file = File(p.join(exportDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
