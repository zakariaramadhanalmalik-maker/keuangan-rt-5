import '../constants/app_constants.dart';
import '../errors/app_exceptions.dart';
import 'currency_formatter.dart';
import 'date_wib_formatter.dart';

/// Validasi input ketat di sisi bisnis sebelum menyentuh database.
class InputValidators {
  InputValidators._();

  static int validateAmountIdr(String rawInput) {
    final int? parsed = CurrencyFormatter.parseStrictRupiah(rawInput);
    if (parsed == null) {
      throw const ValidationException(
        'Nominal harus berupa angka bulat Rupiah yang valid tanpa tanda minus atau desimal.',
      );
    }
    return validateAmountInt(parsed);
  }

  static int validateAmountInt(int amountIdr) {
    if (amountIdr <= 0) {
      throw const ValidationException(
        'Nominal transaksi harus lebih dari Rp 0.',
      );
    }
    if (amountIdr > AppConstants.maxAmountIdr) {
      throw const ValidationException(
        'Nominal melebihi batas maksimum yang diizinkan.',
      );
    }
    return amountIdr;
  }

  static String validateDescription(String rawInput) {
    final String normalized = rawInput.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.length < AppConstants.minDescriptionLength) {
      throw const ValidationException(
        'Keterangan transaksi minimal ${AppConstants.minDescriptionLength} karakter.',
      );
    }
    if (normalized.length > AppConstants.maxDescriptionLength) {
      throw const ValidationException(
        'Keterangan transaksi maksimal ${AppConstants.maxDescriptionLength} karakter.',
      );
    }
    return normalized;
  }

  static String validateVoidReason(String rawInput) {
    final String normalized = rawInput.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.length < AppConstants.minVoidReasonLength) {
      throw const ValidationException(
        'Alasan pembatalan minimal ${AppConstants.minVoidReasonLength} karakter.',
      );
    }
    if (normalized.length > AppConstants.maxVoidReasonLength) {
      throw const ValidationException(
        'Alasan pembatalan maksimal ${AppConstants.maxVoidReasonLength} karakter.',
      );
    }
    return normalized;
  }

  static String validateStorageDate(String rawDate) {
    final String trimmed = rawDate.trim();
    if (!DateWibFormatter.isValidStorageDate(trimmed)) {
      throw const ValidationException(
        'Tanggal transaksi tidak valid. Gunakan format YYYY-MM-DD.',
      );
    }
    return trimmed;
  }

  static String validatePin(String rawPin) {
    final String trimmed = rawPin.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      throw const ValidationException(
        'PIN wajib terdiri dari tepat ${AppConstants.pinLength} digit angka.',
      );
    }
    // Tolak pola PIN terlalu lemah saat pembuatan PIN baru
    if (RegExp(r'^(\d)\1{5}$').hasMatch(trimmed)) {
      throw const ValidationException(
        'PIN terlalu mudah ditebak (jangan gunakan angka sama berulang).',
      );
    }
    const List<String> weakSequences = <String>[
      '123456',
      '654321',
      '012345',
      '543210',
      '112233',
      '121212',
    ];
    if (weakSequences.contains(trimmed)) {
      throw const ValidationException(
        'PIN terlalu mudah ditebak. Pilih kombinasi angka lain.',
      );
    }
    return trimmed;
  }

  static String validateStrongPassphrase(String raw) {
    if (raw.length < AppConstants.minPassphraseLength) {
      throw const ValidationException(
        'Frasa sandi minimal ${AppConstants.minPassphraseLength} karakter.',
      );
    }
    final bool hasLetter = RegExp(r'[A-Za-z]').hasMatch(raw);
    final bool hasDigit = RegExp(r'\d').hasMatch(raw);
    if (!hasLetter || !hasDigit) {
      throw const ValidationException(
        'Frasa sandi wajib mengandung kombinasi huruf dan angka.',
      );
    }
    return raw;
  }

  /// Menetralkan potensi CSV formula injection (`=`, `+`, `-`, `@`, `\t`, `\r`).
  static String sanitizeCsvCell(String input) {
    if (input.isEmpty) {
      return input;
    }
    final String first = input[0];
    if (first == '=' ||
        first == '+' ||
        first == '-' ||
        first == '@' ||
        first == '\t' ||
        first == '\r') {
      return "'$input";
    }
    return input;
  }
}
