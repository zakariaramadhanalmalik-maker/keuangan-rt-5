import 'package:intl/intl.dart';

/// Utilitas tanggal & waktu eksplisit dalam zona waktu Asia/Jakarta (WIB / UTC+7).
/// Tidak memakai paket tz database eksternal karena WIB tidak memiliki DST.
class DateWibFormatter {
  DateWibFormatter._();

  static const Duration wibOffset = Duration(hours: 7);

  static const List<String> _monthNamesId = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static const List<String> _monthNamesFullId = <String>[
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  /// Mengembalikan DateTime UTC yang digeser ke komponen lokal WIB (+07:00).
  static DateTime nowWibComponents() => DateTime.now().toUtc().add(wibOffset);

  static int nowEpochMs() => DateTime.now().toUtc().millisecondsSinceEpoch;

  static DateTime toWibComponents(int epochMs) {
    return DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: true).add(wibOffset);
  }

  /// ISO-8601 lengkap dengan offset +07:00 (mis. `2026-12-31T20:30:15+07:00`).
  static String formatIsoWib(int epochMs) {
    final DateTime d = toWibComponents(epochMs);
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${p2(d.month)}-${p2(d.day)}T${p2(d.hour)}:${p2(d.minute)}:${p2(d.second)}+07:00';
  }

  static String formatIsoWibNow() => formatIsoWib(nowEpochMs());

  /// Tanggal penyimpanan kanonis `YYYY-MM-DD`.
  static String formatStorageDate(DateTime date) {
    return DateFormat('yyyy-MM-dd').format(date);
  }

  static String todayStorageDateWib() {
    final DateTime d = nowWibComponents();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// Validasi ketat format `YYYY-MM-DD`.
  static bool isValidStorageDate(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return false;
    }
    final List<String> parts = value.split('-');
    final int? year = int.tryParse(parts[0]);
    final int? month = int.tryParse(parts[1]);
    final int? day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) {
      return false;
    }
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) {
      return false;
    }
    final DateTime reconstructed = DateTime.utc(year, month, day);
    return reconstructed.year == year &&
        reconstructed.month == month &&
        reconstructed.day == day;
  }

  /// Format tampilan tanggal ringkas Indonesia: `31 Des 2026`.
  static String formatDisplayDate(String storageDate) {
    if (!isValidStorageDate(storageDate)) {
      return storageDate;
    }
    final List<String> p = storageDate.split('-');
    final int day = int.parse(p[2]);
    final int month = int.parse(p[1]);
    final int year = int.parse(p[0]);
    return '$day ${_monthNamesId[month - 1]} $year';
  }

  /// Format tanggal dan jam WIB: `31 Des 2026, 20:30 WIB`.
  static String formatDisplayDateTimeWib(int epochMs) {
    final DateTime d = toWibComponents(epochMs);
    final String hh = d.hour.toString().padLeft(2, '0');
    final String mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${_monthNamesId[d.month - 1]} ${d.year}, $hh:$mm WIB';
  }

  /// Format label bulan: `Desember 2026`.
  static String formatMonthYear(int year, int month) {
    return '${_monthNamesFullId[month - 1]} $year';
  }

  /// Format stempel nama file aman: `20261231_203015`.
  static String fileTimestampNow() {
    final DateTime d = nowWibComponents();
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${d.year}${p2(d.month)}${p2(d.day)}_${p2(d.hour)}${p2(d.minute)}${p2(d.second)}';
  }
}
