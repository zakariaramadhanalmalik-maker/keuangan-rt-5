import 'package:flutter/material.dart';

/// Design tokens diekstrak dari `CONTOH TAMPILAN APLIKASI.jpeg`
/// dengan penyesuaian kontras WCAG AA (>= 4.5:1) untuk teks kecil.
class DesignTokens {
  DesignTokens._();

  // Palet Warna Utama (diekstrak dari referensi visual)
  // Header "KEUANGAN RT" (sampel #459242, diperkuat ke #2E7D32 agar kontras teks tinggi)
  static const Color brandGreen = Color(0xFF2E7D32);
  // Saldo "Rp 0" (sampel #225922)
  static const Color saldoGreen = Color(0xFF225922);
  // Latar lembut hijau untuk badge/highlight
  static const Color greenSoftBg = Color(0xFFEAF5EB);
  static const Color greenBorder = Color(0xFFB7DFBA);

  // Uang Keluar (sampel ikon #CB5B59, ringkasan #D7534E, teks kecil AA #B83732)
  static const Color expenseRed = Color(0xFFB83732);
  static const Color expenseRedAccent = Color(0xFFD7534E);
  static const Color redSoftBg = Color(0xFFFDECEB);
  static const Color redBorder = Color(0xFFF2C2C0);

  // Peringatan & Keamanan
  static const Color warningAmber = Color(0xFF9A5B00);
  static const Color warningSoftBg = Color(0xFFFFF4E0);
  static const Color infoSlate = Color(0xFF334155);
  static const Color infoSoftBg = Color(0xFFECF0F3); // Sampel badge "Terbaru"

  // Netral (sampel background #FCFCFC, teks gelap #090909, border #E2E2E2)
  static const Color pageBackground = Color(0xFFF5F6F7);
  static const Color surfaceWhite = Color(0xFFFCFCFC);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color borderSubtle = Color(0xFFE2E2E2);
  static const Color dividerColor = Color(0xFFECEEEF);
  static const Color textPrimary = Color(0xFF090909);
  static const Color textSecondary = Color(0xFF4B5563);
  static const Color textMuted = Color(0xFF64748B);
  static const Color disabledBg = Color(0xFFF1F3F5);
  static const Color disabledText = Color(0xFF94A3B8);

  // Radius Sudut
  static const double radiusSmall = 8.0;
  static const double radiusMedium = 12.0;
  static const double radiusLarge = 16.0;
  static const double radiusPill = 999.0;

  // Spasi
  static const double space4 = 4.0;
  static const double space8 = 8.0;
  static const double space12 = 12.0;
  static const double space16 = 16.0;
  static const double space20 = 20.0;
  static const double space24 = 24.0;

  // Bayangan minimal (desain flat-bordered sesuai referensi)
  static const List<BoxShadow> cardShadow = <BoxShadow>[
    BoxShadow(
      color: Color(0x0A000000),
      blurRadius: 6,
      offset: Offset(0, 2),
    ),
  ];

  // Tipografi
  static const TextStyle appBrandTitle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w800,
    color: brandGreen,
    letterSpacing: 0.4,
    height: 1.2,
  );

  static const TextStyle rtRwTitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: textPrimary,
    height: 1.3,
  );

  static const TextStyle locationSubtitle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: textSecondary,
    height: 1.35,
  );

  static const TextStyle sectionLabel = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: textPrimary,
    letterSpacing: 0.6,
    height: 1.3,
  );

  static const TextStyle captionUppercase = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    color: textMuted,
    letterSpacing: 0.5,
    height: 1.3,
  );

  static const TextStyle saldoDisplay = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w800,
    color: saldoGreen,
    letterSpacing: -0.5,
    height: 1.15,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  static const TextStyle summaryAmount = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: textPrimary,
  );

  static const TextStyle bodyText = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: textPrimary,
    height: 1.4,
  );

  static const TextStyle bodyMuted = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: textSecondary,
    height: 1.35,
  );
}
