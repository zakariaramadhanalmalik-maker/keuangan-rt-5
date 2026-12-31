/// Konstanta global aplikasi Keuangan RT 005 / RW 006.
class AppConstants {
  AppConstants._();

  static const String appTitle = 'KEUANGAN RT';
  static const String rtRwLabel = 'RT. 005 RW. 006';
  static const String locationLabel = 'Dukuh Tendoksari, Desa Tahunan';
  static const String appVersionLabel = '1.0.0 (Build 1)';
  static const String timezoneLabel = 'WIB (UTC+7)';

  static const int currentDbSchemaVersion = 1;
  static const String databaseFileName = 'keuangan_rt_005_rw_006.db';

  // Format cadangan & snapshot
  static const String backupMagicHeader = 'RT005BAK';
  static const int backupFormatVersion = 1;
  static const String backupExtension = 'rtbak';

  static const String snapshotMagicHeader = 'RT005SNAP';
  static const int snapshotFormatVersion = 1;
  static const String snapshotExtension = 'rtsnap';

  // Batas ukuran file impor (25 MB) untuk mencegah DoS/kehabisan memori
  static const int maxImportFileSizeBytes = 25 * 1024 * 1024;

  // Batas nominal transaksi (Rupiah penuh integer 64-bit, maksimum Rp 100 Triliun)
  static const int maxAmountIdr = 100000000000000;

  // Batas panjang teks
  static const int maxDescriptionLength = 200;
  static const int minDescriptionLength = 3;
  static const int minVoidReasonLength = 5;
  static const int maxVoidReasonLength = 200;
  static const int pinLength = 6;
  static const int minPassphraseLength = 10;

  // Parameter KDF OWASP
  static const int pinPbkdf2Iterations = 120000;
  static const int backupPbkdf2Iterations = 210000;
  static const int kdfSaltLengthBytes = 32;
  static const int dbKeyLengthBytes = 32;

  // Kebijakan auto-lock default (detik)
  static const int defaultAutoLockSeconds = 60;
  static const List<int> autoLockOptionsSeconds = <int>[0, 30, 60, 300];

  // Genesis hash untuk rantai hash SHA-256 audit_log
  static const String genesisAuditHash =
      '0000000000000000000000000000000000000000000000000000000000000000';

  // MethodChannel keamanan layar Android (FLAG_SECURE)
  static const String screenSecurityChannel = 'id.rt005rw006.keuangan/security';

  // Kategori bawaan sesuai dokumen Rancangan_Aplikasi_Keuangan_RT_005_RW_006.docx
  static const List<String> defaultIncomeCategories = <String>[
    'Dana Jumputan',
    'Kas Kumpulan RT',
    'Sumbangan',
    'Pendapatan lainnya',
  ];

  static const List<String> defaultExpenseCategories = <String>[
    'Kegiatan RT',
    'Dana Sosial',
    'Operasional Pos Ronda',
    'Pengeluaran lainnya',
  ];
}

enum TransactionType {
  income('IN', 'Uang Masuk'),
  expense('OUT', 'Uang Keluar');

  const TransactionType(this.code, this.label);
  final String code;
  final String label;

  static TransactionType fromCode(String code) {
    switch (code) {
      case 'IN':
        return TransactionType.income;
      case 'OUT':
        return TransactionType.expense;
      default:
        throw ArgumentError('Jenis transaksi tidak dikenal: $code');
    }
  }
}

enum TransactionStatus {
  active('ACTIVE', 'Aktif'),
  voided('VOIDED', 'Dibatalkan');

  const TransactionStatus(this.code, this.label);
  final String code;
  final String label;

  static TransactionStatus fromCode(String code) {
    switch (code) {
      case 'ACTIVE':
        return TransactionStatus.active;
      case 'VOIDED':
        return TransactionStatus.voided;
      default:
        throw ArgumentError('Status transaksi tidak dikenal: $code');
    }
  }
}

enum AppRoleMode {
  treasurer('TREASURER', 'Bendahara (Pengelola Utama)'),
  viewer('VIEWER', 'Pengurus Lain (Baca-Saja)');

  const AppRoleMode(this.code, this.label);
  final String code;
  final String label;

  bool get canWrite => this == AppRoleMode.treasurer;

  static AppRoleMode fromCode(String code) {
    switch (code) {
      case 'TREASURER':
        return AppRoleMode.treasurer;
      case 'VIEWER':
        return AppRoleMode.viewer;
      default:
        throw ArgumentError('Peran lokal tidak dikenal: $code');
    }
  }
}
