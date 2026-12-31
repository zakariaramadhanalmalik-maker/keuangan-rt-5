# Keuangan RT 005 / RW 006 (Dukuh Tendoksari, Desa Tahunan)

Aplikasi pencatatan kas RT **offline-first** berbasis **Flutter & Dart** dengan enkripsi database **SQLCipher AES-256**, penyimpanan kunci di **Android Keystore**, rantai hash audit **SHA-256**, cadangan terenkripsi **AES-256-GCM**, serta pertukaran snapshot **Ed25519** tanpa server cloud atau izin internet.

## Fitur Sesuai Dokumen Spesifikasi
- **Ringkasan Keuangan Otomatis**: Saldo kas (`Total Uang Masuk - Total Uang Keluar`), Total Uang Masuk, Total Uang Keluar.
- **Uang Masuk**: `Dana Jumputan`, `Kas Kumpulan RT`, `Sumbangan`, `Pendapatan lainnya`.
- **Uang Keluar**: `Kegiatan RT`, `Dana Sosial`, `Operasional Pos Ronda`, `Pengeluaran lainnya`.
- **Riwayat Transaksi**: Pencarian, filter jenis, koreksi jurnal teraudit (tanpa hard delete), dan pembatalan/void beralasan wajib.
- **Ekspor Laporan**: PDF, Excel (`.xlsx`), dan CSV siap dibagikan melalui share sheet Android (WhatsApp / penyimpanan lokal).
- **Multi-Ponsel Tanpa Server**: Mode Bendahara (tulis) & Mode Pengurus Lain (Baca-Saja) via snapshot `.rtsnap`.

## Keamanan Android & Release Build
- Tidak menggunakan izin `INTERNET` (`tools:node="remove"` di `AndroidManifest.xml`).
- `android:allowBackup="false"`, `android:usesCleartextTraffic="false"`, `FLAG_SECURE` aktif.
- Release APK dibangun otomatis via GitHub Actions (`.github/workflows/build-apk.yml`) lengkap dengan R8, obfuscation, dan `SHA256SUMS.txt`.
