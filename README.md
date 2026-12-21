# دفتر مخبز PB: أندرويد

## مرة واحدة بس: عمل المفتاح الثابت
على كمبيوتر فيه Java:
    keytool -genkeypair -v -keystore release.jks -alias pbbakery -keyalg RSA -keysize 2048 -validity 10000
    base64 -w0 release.jks      (على ويندوز: certutil -encode release.jks out.txt)
احتفظ بملف release.jks والباسوردات في مكان آمن. لو ضاع المفتاح مش هتقدر تحدّث التطبيق فوق القديم أبدًا.

## الأسرار في GitHub (Settings > Secrets and variables > Actions)
- KEYSTORE_BASE64  = ناتج base64
- KEYSTORE_PASSWORD
- KEY_ALIAS  = pbbakery
- KEY_PASSWORD

## التحديث
عدّل www/index.html وارفعه على main. الـ APK بيظهر في Releases، ونزّله على الموبايل وثبّته فوق القديم، البيانات مش بتتمسح.
