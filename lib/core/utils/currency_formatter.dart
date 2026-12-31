/// Pemformat mata uang Rupiah bilangan bulat murni tanpa double/float.
class CurrencyFormatter {
  CurrencyFormatter._();

  /// Memformat integer Rupiah ke bentuk `Rp 150.000` atau `-Rp 150.000`.
  static String formatRupiah(int amountIdr) {
    final bool isNegative = amountIdr < 0;
    final int absValue = amountIdr.abs();
    final String digits = absValue.toString();
    final StringBuffer buffer = StringBuffer();

    for (int i = 0; i < digits.length; i++) {
      final int positionFromRight = digits.length - i;
      buffer.write(digits[i]);
      if (positionFromRight > 1 && positionFromRight % 3 == 1) {
        buffer.write('.');
      }
    }

    return isNegative ? '-Rp $buffer' : 'Rp $buffer';
  }

  /// Memformat hanya angka bertitik ribuan tanpa awalan `Rp`.
  static String formatThousands(int amountIdr) {
    final String digits = amountIdr.abs().toString();
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final int positionFromRight = digits.length - i;
      buffer.write(digits[i]);
      if (positionFromRight > 1 && positionFromRight % 3 == 1) {
        buffer.write('.');
      }
    }
    return amountIdr < 0 ? '-$buffer' : buffer.toString();
  }

  /// Mengurai input teks pengguna menjadi integer Rupiah murni.
  /// Mengembalikan null bila mengandung desimal/karakter tidak sah atau overflow.
  static int? parseStrictRupiah(String rawInput) {
    final String trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    // Tolak tanda minus atau koma/titik desimal eksplisit di akhir (mis. "100,50")
    if (trimmed.startsWith('-')) {
      return null;
    }

    String cleaned = trimmed.replaceAll(RegExp(r'^Rp\s*', caseSensitive: false), '');
    // Izinkan hanya digit dan pemisah ribuan titik atau spasi
    if (!RegExp(r'^[0-9.\s]+$').hasMatch(cleaned)) {
      return null;
    }
    cleaned = cleaned.replaceAll('.', '').replaceAll(RegExp(r'\s+'), '');
    if (cleaned.isEmpty) {
      return null;
    }

    return int.tryParse(cleaned);
  }
}
