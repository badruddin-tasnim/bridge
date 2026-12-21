# Keep class & method names readable while retaining R8 code/resource shrinking
# (reduces AV static-analysis false positives on open-source sideloaded APKs)
-dontobfuscate

# Preserve source file & line numbers for readable stack traces
-keepattributes SourceFile,LineNumberTable
-keepattributes *Annotation*

# Keep Android entrypoints referenced from XML/Manifest safely
-keepclassmembers class * extends android.app.Activity {
    public void *(android.view.View);
}

# Strip verbose/debug/info logging from release builds so notification titles, toast text and
# other user content never reach logcat on end-user devices. Warnings/errors are kept.
-assumenosideeffects class android.util.Log {
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
