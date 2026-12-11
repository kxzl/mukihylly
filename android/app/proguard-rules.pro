# R8 strips ML Kit classes that it loads by reflection (the component
# registrars), so a release build can crash at the first cutout while a debug
# build works. Found in the OCR spike (docs/research/android-ocr-spike.md). A
# build without these rules also loses the subject segmentation registrar and
# client classes (checked in the review of the camera phone test).
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
