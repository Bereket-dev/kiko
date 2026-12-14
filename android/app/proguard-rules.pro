# Flutter embedding
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# App + Pigeon host APIs (Kotlin ↔ Dart bridges)
-keep class com.bereket.kiko.** { *; }

# SQLCipher / encrypted Drift DB
-keep class net.sqlcipher.** { *; }
-keep class net.zetetic.** { *; }
-dontwarn net.sqlcipher.**

# Strip verbose / debug logs from release (keep w/e for real failures)
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
}
