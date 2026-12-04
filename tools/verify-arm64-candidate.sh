#!/usr/bin/env bash
# Verify one offline EON build. This command never publishes or changes an APK.
set -euo pipefail
export LC_ALL=C
expected_cert=e2592897c13feacdbe7771bbdebd3c6127d504279c8fee61ed64dde9cb48df32
expected_package=com.magral.eon

fail() { printf '%s\n' "$1" >&2; exit 1; }
[[ $# == 3 ]] || fail 'Использование: verify-arm64-candidate.sh APK ОЖИДАЕМАЯ_ВЕРСИЯ ОЖИДАЕМЫЙ_VERSION_CODE'
apk=$1 version=$2 code=$3
[[ -f $apk && $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.-]+)?$ &&
   $code =~ ^[1-9][0-9]{0,9}$ ]] || fail 'Укажите существующий APK, точную версию и числовой versionCode.'
(( code > 2 && code <= 2100000000 )) || fail 'versionCode должен быть больше опубликованного v0.2.1 (2).'
for bin in aapt2 apksigner zipalign python3 sha256sum; do
    command -v "$bin" >/dev/null || fail "Не найден инструмент: $bin"
done
badging=$(aapt2 dump badging "$apk") || fail 'Манифест APK не читается.'
[[ $badging == "package: name='$expected_package' versionCode='$code' versionName='$version' "* ]] ||
    fail 'У APK другой идентификатор, версия или versionCode.'
if grep -q '^application-debuggable' <<<"$badging"; then fail 'Отладочный APK не считается кандидатом.'; fi
python3 - "$apk" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as apk:
    libraries = [name.split("/") for name in apk.namelist()
                 if name.startswith("lib/") and name.endswith(".so")]
    if not libraries or any(len(parts) != 3 or parts[1] != "arm64-v8a" for parts in libraries):
        raise SystemExit("APK: требуются библиотеки только arm64-v8a.")
    if not any(parts[2] == "libEON.so" for parts in libraries):
        raise SystemExit("APK: отсутствует библиотека EON для ARM64.")
    for parts in libraries:
        with apk.open("/".join(parts)) as native:
            header = native.read(20)
        if header[:6] != b"\x7fELF\x02\x01" or int.from_bytes(header[18:20], "little") != 183:
            raise SystemExit("APK: архитектура библиотеки не совпадает с arm64-v8a.")
PY
zipalign -c 4 "$apk" || fail 'APK не прошёл проверку выравнивания.'
verified=$(apksigner verify --verbose --print-certs "$apk") || fail 'APK не прошёл проверку Android-подписи.'
grep -Fxq 'Number of signers: 1' <<<"$verified" || fail 'Ожидается один подписант.'
grep -Fxq "Signer #1 certificate SHA-256 digest: $expected_cert" <<<"$verified" ||
    fail 'APK подписан не тем ключом, что EON v0.2.1.'
grep -Eq '^Verified using v[23] scheme .*: true$' <<<"$verified" ||
    fail 'У APK нет подтверждённой подписи v2/v3.'
read -r digest _ < <(sha256sum "$apk")
printf 'PACKAGE=%s\nVERSION=%s\nVERSION_CODE=%s\nABI=arm64-v8a\nCERT_SHA256=%s\nAPK_SHA256=%s\n' \
    "$expected_package" "$version" "$code" "$expected_cert" "$digest"
