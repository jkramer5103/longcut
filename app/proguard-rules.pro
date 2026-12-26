# sherpa-onnx liest die Konfiguration über JNI aus den Feldnamen.
-keep class com.k2fsa.sherpa.onnx.** { *; }
# Nur für Formate, die wir nicht auspacken.
-dontwarn org.apache.commons.compress.**
# Crash reports a user attaches to an issue must be readable; the code is public anyway.
-keepnames class io.github.norobb.longcut.** { *; }
# Shizuku builds it by name in a process of its own.
-keep class io.github.norobb.longcut.InstallService { <init>(); }
