-dontobfuscate

# for JNI interfacing
-keep class com.wilsondev.mpvsrt.MPVLib {
	*;
}

# 设置页子页面（PreferenceActivity$GeneralPreference 等）通过 XML 的 app:fragment 属性
# 反射实例化，防止 R8 裁剪后点击设置项崩溃
-keep public class com.wilsondev.mpvsrt.preferences.PreferenceActivity$* {
	*;
}
