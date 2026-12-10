# ML Kit (tradução): os registradores de componentes são achados por nome, via
# <meta-data> no manifesto, e criados por reflexão. No R8 em modo completo um
# "-keep class" sem membros não preserva o construtor, e o plugin
# google_mlkit_translation falhava ao registrar no APK de release
# (NullPointerException em RemoteModelManager.getInstance()).
-keep class * implements com.google.firebase.components.ComponentRegistrar { <init>(); *; }
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_translate.** { *; }
-keep class com.google.android.gms.internal.mlkit_common.** { *; }
-dontwarn com.google.mlkit.**
