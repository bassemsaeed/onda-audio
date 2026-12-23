# Onda Release R8 / ProGuard Optimization Rules
-optimizationpasses 5
-allowaccessmodification
-repackageclasses ''

# Strip verbose debug logging in release builds for zero hot-path overhead
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
    public static int i(...);
}

# Preserve Flutter engine & native platform channel entry points
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class com.onda.onda.MainActivity { *; }
-keep class com.onda.onda.engine.OndaPlaybackService { *; }

# Preserve NewPipeExtractor & Rhino JS engine signatures
-keep class org.schabi.newpipe.extractor.** { *; }
-dontwarn org.mozilla.javascript.**
-dontwarn org.jsoup.**
-dontwarn com.grack.nanojson.**

# Preserve AndroidX Media3 & OkHttp
-keep class androidx.media3.** { *; }
-dontwarn okhttp3.**
-dontwarn okio.**

# Flutter optional Play Core deferred components (not used)
-dontwarn com.google.android.play.core.**
