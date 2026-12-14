#!/usr/bin/env bash
# Linux debug bundle, isolated saves. Run under xvfb-run -s '-screen 0 960x540x24'.
set -eu
game=$(realpath "$1")
out=$(realpath -m "$2")
mkdir -p "$out"
home=$(mktemp -d)
export LIBGL_ALWAYS_SOFTWARE=1
cd "$(dirname "$game")"
pid=
stop_game() {
    if [[ -n "$pid" ]]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
        pid=
    fi
}
trap 'stop_game; rm -rf "$home"' EXIT
frame() {
    local seed=$1 year=$2 region=$3 page=$4 file="$out/$5"
    export DM_SAVE_HOME="$home/$seed"
    mkdir -p "$DM_SAVE_HOME"
    "$game" --config=eon.story_source="${source_log:-book}" --config=eon.story_seed="$seed" --config=eon.story_year="$year" \
        --config=eon.story_region="$region" --config=eon.story_page="$page" >"$file.log" 2>&1 &
    pid=$!
    for _ in {1..300}; do
        if grep -q 'EON STORY READY' "$file.log"; then break; fi
        if ! kill -0 "$pid" || grep -q 'ERROR:SCRIPT' "$file.log"; then tail "$file.log"; exit 1; fi
        sleep .5
    done
    grep 'EON STORY READY' "$file.log"
    sleep .6
    import -window root "$file.png"
    stop_game
    if grep -Eq 'ERROR:(SCRIPT|GUI|CRASH)|EON .*SAVE ERROR' "$file.log"; then exit 1; fi
}
story() {
    local seed=$1 year=$2 region=$3 pages=$4
    frame "$seed" "$year" "$region" "$pages" "$seed-original"
    grep -q 'READY · year=0 ' "$out/$seed-original.log"
    for ((i=1;i<=pages;i++)); do
        frame "$seed" "$year" "$region" "$i" "$seed-$i"
        grep -q "READY · year=$year " "$out/$seed-$i.log"
    done
    compare -metric AE "$out/$seed-original.png" "$out/$seed-$pages.png" null:
    echo " identical pixels after reload for $seed"
}
story 87867631 255 59 3
story 3874973 194 101 4
frame 3874973 195 93 1 fork
grep -q 'READY offer 195' "$out/fork.log"
story 210086374 143 40 2
source_log=diet
frame 213751889 5 0 2 213751889-2
source_log=biome
frame 213856618 3 0 1 213856618-1
source_log=trait
frame 213961347 8 0 1 213961347-1
