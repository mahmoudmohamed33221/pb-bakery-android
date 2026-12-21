#!/usr/bin/env bash
# توقيع الـ APK بالمفتاح الثابت. بيتنفذ من GitHub Actions.
# المدخلات (متغيرات بيئة): KEYSTORE_B64  KS_PASS  KEY_ALIAS  KEY_PASS
# الاستخدام: bash scripts/sign-apk.sh <unsigned.apk> <output.apk>
#
# بيعالج تلقائيًا الأخطاء الشائعة:
#  - مسافة أو سطر زيادة في آخر الباسورد/الـ alias (من النسخ واللصق)
#  - base64 فيه سطور -----BEGIN/END----- أو CRLF (ناتج certutil بتاع ويندوز)
#  - اسم الـ alias غلط أو حروفه كبيرة/صغيرة مختلفة (بيدور على الصح لوحده)
#  - باسورد المفتاح غير مضبوط أو مختلف (بيجرب باسورد المخزن)
# ولو فيه مشكلة حقيقية بيقولك السبب بالظبط بدل ما يفشل من غير شرح.
set -uo pipefail

IN_APK="${1:?لازم تحدد ملف الـ APK غير الموقّع}"
OUT_APK="${2:?لازم تحدد اسم الـ APK الناتج}"
WORK="$(mktemp -d)"
JKS="$WORK/release.jks"
trap 'rm -rf "$WORK"' EXIT

ZIPALIGN="${ZIPALIGN:-}"
APKSIGNER="${APKSIGNER:-}"
if [ -z "$ZIPALIGN" ] || [ -z "$APKSIGNER" ]; then
  BT="$(ls -d "${ANDROID_HOME:?ANDROID_HOME مش متحدد}"/build-tools/* | sort -V | tail -1)"
  ZIPALIGN="${ZIPALIGN:-$BT/zipalign}"
  APKSIGNER="${APKSIGNER:-$BT/apksigner}"
fi

die() { echo "::error::$*"; echo "❌ $*"; exit 1; }
trim() { printf '%s' "$1" | tr -d '\r\n' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'; }
unquote() { printf '%s' "$1" | sed -E "s/^([\"'])(.*)\1\$/\2/"; }

# ---------- 1) التأكد إن الأسرار موجودة ----------
missing=""
[ -z "$(trim "${KEYSTORE_B64:-}")" ] && missing="$missing KEYSTORE_BASE64"
[ -z "$(trim "${KS_PASS:-}")" ]      && missing="$missing KEYSTORE_PASSWORD"
if [ -n "$missing" ]; then
  die "الأسرار دي فاضية أو مش متضافة في GitHub (Settings > Secrets and variables > Actions):$missing"
fi
KS_PASS_T="$(trim "$KS_PASS")"
KEY_PASS_T="$(trim "${KEY_PASS:-}")"
KEY_ALIAS_T="$(trim "${KEY_ALIAS:-}")"

# ---------- 2) فك تشفير المفتاح ----------
printf '%s' "$KEYSTORE_B64" | grep -v -- '-----' | tr -d ' \t\r\n' > "$WORK/ks.b64"
if ! base64 -d "$WORK/ks.b64" > "$JKS" 2>/dev/null; then
  base64 -d -i "$WORK/ks.b64" > "$JKS" 2>/dev/null || \
    die "KEYSTORE_BASE64 مش base64 سليم. اعمل base64 -w0 release.jks وحط الناتج كله في السر من غير أي زيادة."
fi
SIZE=$(wc -c < "$JKS")
[ "$SIZE" -gt 100 ] || die "ملف المفتاح بعد فك التشفير صغير جدًا ($SIZE بايت). غالبًا KEYSTORE_BASE64 ناقص أو اتقطع."
echo "✔ تم فك المفتاح ($SIZE بايت)"

# ---------- 3) فتح المخزن بأحد الباسوردات المحتملة ----------
STORE_PASS=""
LIST_OUT=""
for cand in "$KS_PASS_T" "$(unquote "$KS_PASS_T")"; do
  for st in "" "-storetype PKCS12" "-storetype JKS"; do
    # shellcheck disable=SC2086
    if out="$(keytool -list $st -keystore "$JKS" -storepass "$cand" 2>&1)"; then
      STORE_PASS="$cand"; LIST_OUT="$out"; break 2
    fi
    LAST_ERR="$out"
  done
done
if [ -z "$STORE_PASS" ]; then
  echo "$LAST_ERR" | grep -vi "^Picked up" | head -5
  if echo "$LAST_ERR" | grep -qi "password was incorrect\|Keystore was tampered"; then
    die "باسورد المخزن (KEYSTORE_PASSWORD) غلط. اكتبه تاني في GitHub Secrets بالظبط زي ما استخدمته وقت عمل المفتاح."
  fi
  die "المفتاح مش مقروء (مش بصيغة JKS/PKCS12 سليمة). اعمل base64 تاني من ملف release.jks الأصلي."
fi
echo "✔ تم فتح المخزن"
echo "$LIST_OUT" | grep -iE "Keystore type|Your keystore|PrivateKeyEntry|trustedCertEntry" || true

# ---------- 4) تحديد الـ alias الصح ----------
mapfile -t ALIASES < <(echo "$LIST_OUT" | grep "PrivateKeyEntry" | sed -E 's/, [A-Z][a-z]{2} [0-9]{1,2}, [0-9]{4},.*//; s/, [0-9]{1,2}\/[0-9]{1,2}\/[0-9]{2,4},.*//; s/, PrivateKeyEntry.*//')
[ "${#ALIASES[@]}" -gt 0 ] || die "المخزن مفيهوش مفتاح خاص (PrivateKeyEntry). لازم تعمل المفتاح بـ keytool -genkeypair زي ما في README."
ALIAS=""
for a in "${ALIASES[@]}"; do
  if [ "${a,,}" = "${KEY_ALIAS_T,,}" ] && [ -n "$KEY_ALIAS_T" ]; then ALIAS="$a"; break; fi
done
if [ -z "$ALIAS" ]; then
  if [ "${#ALIASES[@]}" -eq 1 ]; then
    ALIAS="${ALIASES[0]}"
    echo "⚠ الـ alias في السر KEY_ALIAS ('$KEY_ALIAS_T') مش موجود. هستخدم الموجود فعلًا في المفتاح: '$ALIAS'"
  else
    die "KEY_ALIAS ('$KEY_ALIAS_T') مش موجود. الأسماء الموجودة: ${ALIASES[*]}"
  fi
fi
echo "✔ alias = $ALIAS"

# ---------- 5) zipalign ----------
"$ZIPALIGN" -p -f 4 "$IN_APK" "$WORK/aligned.apk" || die "فشل zipalign"

# ---------- 6) التوقيع (بنجرب باسورد المفتاح ثم باسورد المخزن) ----------
SIGNED=0
for kp in "$KEY_PASS_T" "$(unquote "$KEY_PASS_T")" "$STORE_PASS"; do
  [ -n "$kp" ] || continue
  export SIGN_KS_PASS="$STORE_PASS" SIGN_KEY_PASS="$kp"
  if "$APKSIGNER" sign --ks "$JKS" --ks-pass env:SIGN_KS_PASS --ks-key-alias "$ALIAS" \
       --key-pass env:SIGN_KEY_PASS --out "$OUT_APK" "$WORK/aligned.apk" 2>"$WORK/sign.err"; then
    SIGNED=1; break
  fi
done
if [ "$SIGNED" -ne 1 ]; then
  grep -vi "^Picked up" "$WORK/sign.err" | head -5
  die "فشل التوقيع. غالبًا KEY_PASSWORD غلط. (لو المفتاح اتعمل بنفس الباسورد للاتنين، خلي KEY_PASSWORD = KEYSTORE_PASSWORD)"
fi

# ---------- 7) التحقق ----------
"$APKSIGNER" verify --print-certs "$OUT_APK" | grep -iE "Signer #1 certificate (DN|SHA-256)" || true
"$APKSIGNER" verify "$OUT_APK" || die "التحقق من توقيع الـ APK فشل"
echo "✅ الـ APK اتوقّع واتحقق منه: $OUT_APK"
