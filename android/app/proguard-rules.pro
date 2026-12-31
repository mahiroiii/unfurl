# Called from the reading pages by name.
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
