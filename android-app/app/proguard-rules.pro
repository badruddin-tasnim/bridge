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
