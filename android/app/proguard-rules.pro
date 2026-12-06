# Flutter Wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Flutter Deferred Components & Google Play Core (dontwarn)
-dontwarn com.google.android.play.core.**
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**

# Audio Service & Just Audio Background
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.just_audio.** { *; }
-keep class androidx.media.** { *; }
-keep class androidx.media3.** { *; }

# Local Notifications
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# Sqflite
-keep class com.tekartik.sqflite.** { *; }

# Audio Recording & Speech Recognition & Whisper FFI
-keep class com.llfbandit.record.** { *; }
-keep class com.devac.whisper_flutter_new.** { *; }
-keep class com.csdcorp.speech_to_text.** { *; }
-keep class dev.fluttercommunity.plus.share.** { *; }
-keep class com.crazecoder.openfile.** { *; }
-keep class androidx.core.content.FileProvider { *; }
-keepclassmembers class * extends androidx.core.content.FileProvider { *; }
-keep class com.superlist.super_native_extensions.** { *; }
-keep class dev.irondash.** { *; }
-keep class io.flutter.plugins.webviewflutter.** { *; }
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,JavascriptInterface
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# Desugaring warnings suppression
-dontwarn java.time.**
