# sherpa-onnx liest die Konfiguration über JNI aus den Feldnamen.
-keep class com.k2fsa.sherpa.onnx.** { *; }
# Nur für Formate, die wir nicht auspacken.
-dontwarn org.apache.commons.compress.**
