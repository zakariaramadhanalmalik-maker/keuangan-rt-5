# Flutter & SQLCipher R8/ProGuard rules
-keep class net.sqlcipher.** { *; }
-keep class net.sqlcipher.database.** { *; }
-dontwarn net.sqlcipher.**

# flutter_secure_storage
-keep class com.it_nomads.fluttersecurestorage.** { *; }

# local_auth / AndroidX BiometricPrompt
-keep class androidx.biometric.** { *; }

# Flutter embedding & plugins
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Abaikan referensi opsional Play Core deferred components (APK standalone, bukan Play Bundle)
-dontwarn com.google.android.play.core.**

# Hapus log debug/verbose pada build rilis
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
