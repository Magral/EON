#!/usr/bin/env bash
# Non-publishing key preflight. Signs a disposable, non-executable archive.
set +x
set -euo pipefail
umask 077

usage() {
    printf '%s\n' 'Использование: EON_KEYSTORE_PASSWORD=(секрет CI) verify-signing-key.sh путь-к-keystore SHA256-сертификата [alias]' >&2
    exit 2
}

[[ $# -ge 2 && $# -le 3 && -n ${EON_KEYSTORE_PASSWORD:-} ]] || usage
keystore=$1
expected=${2,,}
alias=${3:-eon-release}
[[ -f $keystore && $expected =~ ^[0-9a-f]{64}$ && $alias =~ ^[A-Za-z0-9_.-]+$ ]] || usage
unset actual
command -v keytool >/dev/null
command -v jar >/dev/null
command -v jarsigner >/dev/null

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
if ! keytool -exportcert -keystore "$keystore" -alias "$alias" \
    -storepass:env EON_KEYSTORE_PASSWORD > "$work/expected-cert.der" 2>/dev/null; then
    printf '%s\n' 'Не удалось прочитать сертификат ключа. Проверьте секреты и имя ключа.' >&2
    exit 1
fi
read -r actual _ < <(sha256sum "$work/expected-cert.der")
if [[ $actual != "$expected" ]]; then
    printf '%s\n' 'Сертификат не соответствует предыдущему Android-релизу. Подписание остановлено.' >&2
    exit 1
fi
# Checking the public certificate is not enough: prove the alias has a usable private key.
printf '%s\n' 'EON signing key readiness check' > "$work/challenge.txt"
jar --create --file "$work/probe.jar" -C "$work" challenge.txt
if ! jarsigner -keystore "$keystore" -storepass:env EON_KEYSTORE_PASSWORD \
    -keypass:env EON_KEYSTORE_PASSWORD -signedjar "$work/signed.jar" "$work/probe.jar" "$alias" > /dev/null 2>&1 ||
    ! LC_ALL=C jarsigner -J-Duser.language=en -J-Duser.country=US -verify -keystore "$keystore" \
    -storepass:env EON_KEYSTORE_PASSWORD "$work/signed.jar" "$alias" 2>/dev/null | grep -Fxq 'jar verified.'; then
    printf '%s\n' 'Сертификат совпадает, но закрытый ключ не смог подписать контрольный архив.' >&2
    exit 1
fi
printf '%s\n' 'Проверка пройдена: сертификат совпадает, закрытый ключ подписал контрольный архив.'
