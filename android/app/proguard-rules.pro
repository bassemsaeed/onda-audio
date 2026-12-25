# Onda Release R8 / ProGuard Rules
# Matches official TeamNewPipe/NewPipe rules so Rhino JS deobfuscation & protobuf
# work identically in release APKs (preventing HTTP 403 / empty audio streams).
-dontobfuscate

# Preserve Flutter engine & native platform channel entry points
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class com.onda.onda.MainActivity { *; }
-keep class com.onda.onda.engine.OndaPlaybackService { *; }
-keep class com.onda.onda.engine.OndaVideoActivity { *; }
-keep class com.onda.onda.engine.OndaEngineRegistry { *; }

# Official NewPipeExtractor keep rules
-keep class org.schabi.newpipe.extractor.** { *; }
-keep class org.schabi.newpipe.extractor.timeago.patterns.** { *; }
-dontwarn com.grack.nanojson.**
-dontwarn org.jsoup.**

# Official Rhino JS engine rules (CRITICAL for YouTube signature/n-param decryption!)
-keep class org.mozilla.javascript.* { *; }
-keep class org.mozilla.javascript.** { *; }
-keep class org.mozilla.javascript.engine.** { *; }
-keep class org.mozilla.classfile.ClassFileWriter
-dontwarn org.mozilla.javascript.JavaToJSONConverters
-dontwarn org.mozilla.javascript.tools.**
-keep class javax.script.** { *; }
-dontwarn javax.script.**
-keep class jdk.dynalink.** { *; }
-dontwarn jdk.dynalink.**

# Protobuf lite fields used by NewPipeExtractor InnerTube parsing
-keepclassmembers class * extends com.google.protobuf.GeneratedMessageLite {
    <fields>;
}

# Preserve AndroidX Media3 & OkHttp
-keep class androidx.media3.** { *; }
-dontwarn okhttp3.**
-dontwarn okio.**

# ML Kit On-Device Translation
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**
-dontwarn com.google.firebase.**

# Flutter optional Play Core deferred components (not used)
-dontwarn com.google.android.play.core.**
