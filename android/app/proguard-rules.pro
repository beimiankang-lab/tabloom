# google_mlkit_text_recognition references optional script recognizers that
# this app does not use (it bundles Latin + Chinese only). Their APIs can be
# absent without affecting the two scripts we call.
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
