#!/usr/bin/env bash
# Prepare a private APK for external signing, never for publication.
set -euo pipefail
export LC_ALL=C
umask 077

fail() { printf '%s\n' "$1" >&2; exit 1; }
[[ $# == 4 ]] ||
    fail 'Использование: BOB_JAR=/путь/bob.jar bash tools/build-arm64-candidate.sh SHA ВЕРСИЯ VERSION_CODE НОВЫЙ_КАТАЛОГ'
commit=$1 version=$2 code=$3
[[ $commit =~ ^[0-9a-f]{40}$ && $version =~ ^1\.0\.0(-rc\.[1-9][0-9]*)?$ &&
   $code =~ ^[1-9][0-9]{0,9}$ ]] || fail 'Укажите полный SHA, 1.0.0 или 1.0.0-rc.N и числовой versionCode.'
(( code > 2 && code <= 2100000000 )) || fail 'versionCode должен быть больше опубликованного v0.2.1 (2).'
[[ -n ${BOB_JAR:-} && -f $BOB_JAR ]] || fail 'Укажите путь к Defold 1.14.1 в BOB_JAR.'
bob=$(realpath "$BOB_JAR")
if [[ -n ${EON_VISUAL_CORE_ZIP:-} ]]; then EON_VISUAL_CORE_ZIP=$(realpath "$EON_VISUAL_CORE_ZIP"); fi
out=$(realpath -m "$4")
[[ ! -e $out && ! -L $4 && -d $(dirname "$out") ]] || fail 'Выберите новый каталог в существующей приватной папке.'
cd "$(dirname "${BASH_SOURCE[0]}")/.."
commit_tree=$(git rev-parse --verify "$commit^{tree}") || fail 'Коммит не найден локально.'
[[ $(git cat-file -t "$commit") == commit ]] || fail 'Укажите SHA коммита, а не тега или дерева.'
bob_info=$(java -jar "$bob" --version)
grep -Eq '^bob[.]jar version: 1[.]14[.]1[[:space:]]+sha1:' <<<"$bob_info" ||
    fail 'Нужен Bob от Defold 1.14.1.'

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/source"
git archive --format=tar "$commit" | tar -xf - -C "$tmp/source"
cd "$tmp/source"
grep -Fxq 'package = com.magral.eon' game.project || fail 'Неверный пакет в исходном коммите.'
core_url=https://github.com/Magral/Defold-Visual-Core/archive/f5308bf901c9026c2ea3d50003b4878612c5d880.zip
grep -Fxq "dependencies#0 = $core_url" game.project || fail 'Зависимость Visual Core отличается от закреплённой версии.'
read -r core_cache_key _ < <(printf '%s' "$core_url" | sha1sum)
core_cache=".internal/lib/${core_cache_key}-.zip"
printf '[project]\nversion = %s\n\n[android]\nversion_code = %s\n' "$version" "$code" > "$tmp/candidate.settings"
mkdir "$tmp/home"
bob_cmd=(java "-Duser.home=$tmp/home" -jar "$bob" --settings "$tmp/candidate.settings")
if [[ -n ${EON_VISUAL_CORE_ZIP:-} ]]; then
    [[ -f $EON_VISUAL_CORE_ZIP ]] || fail 'Локальный архив Visual Core не найден.'
    read -r core_digest _ < <(sha256sum "$EON_VISUAL_CORE_ZIP")
    [[ $core_digest == 094cf57416c5570df6a3a0537bab751ed7a74189ca34800b1800efeebc1e47c9 ]] ||
        fail 'Локальный архив не совпадает с закреплённым Visual Core.'
    mkdir -p .internal/lib
    cp -- "$EON_VISUAL_CORE_ZIP" "$core_cache"
else
    "${bob_cmd[@]}" resolve
    read -r core_digest _ < <(sha256sum "$core_cache")
fi
"${bob_cmd[@]}" --platform arm64-android --architectures arm64-android --variant release \
    --archive --bundle-format apk --bundle-output "$tmp/bundle" build bundle
apk="$tmp/bundle/EON/EON.apk"
[[ -s $apk ]] || fail 'Bob не создал APK.'
read -r bob_digest _ < <(sha256sum "$bob")
read -r input_digest _ < <(sha256sum "$apk")
mkdir -- "$out"
install -m 600 "$apk" "$out/EON-signing-input.apk"
printf 'SOURCE_SHA=%s\nSOURCE_TREE=%s\nDEFOLD=1.14.1\nBOB_SHA256=%s\nVISUAL_CORE_SHA256=%s\nVERSION=%s\nVERSION_CODE=%s\nSIGNING_INPUT_SHA256=%s\n' \
    "$commit" "$commit_tree" "$bob_digest" "$core_digest" "$version" "$code" "$input_digest" > "$out/build-input.txt"
printf '%s\n' 'Вход для прежней подписи подготовлен. Не устанавливать и не публиковать.'
