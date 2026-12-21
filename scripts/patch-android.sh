#!/usr/bin/env bash
# بيتنفذ بعد "npx cap add android" ويضيف الصلاحيات ورقم الإصدار
set -e
RUN="${1:-1}"
M=android/app/src/main/AndroidManifest.xml
sed -i 's#</manifest>#    <uses-permission android:name="android.permission.CAMERA" />\n    <uses-permission android:name="android.permission.VIBRATE" />\n    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28" />\n    <uses-feature android:name="android.hardware.camera" android:required="false" />\n    <uses-feature android:name="android.hardware.camera.autofocus" android:required="false" />\n</manifest>#' "$M"
cp native/MainActivity.java android/app/src/main/java/com/pbbakery/app/MainActivity.java
# كل بناء ياخد رقم أعلى عشان الأندرويد يقبل التحديث فوق القديم
sed -i -E "s/versionCode( ?=?) ?[0-9]+/versionCode\1 $RUN/" android/app/build.gradle
sed -i "s/versionName \".*\"/versionName \"1.$RUN\"/" android/app/build.gradle
grep -n "CAMERA" "$M"; grep -n "version" android/app/build.gradle
