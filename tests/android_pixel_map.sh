#!/usr/bin/env bash
set -euo pipefail

# Match a new process and this restart, not earlier frames in the same log.
reload_map_after() {
    local log=$1 after=$2 pid=$3
    awk -v after="$after" -v pid="$pid" '
        NR>after && $3==pid && $5=="D" && $6=="defold" && match($0,/DEBUG:SCRIPT: /) {
            entry=substr($0,RSTART+length("DEBUG:SCRIPT: ")); sub(/\r$/, "", entry)
            if (entry=="EON ANDROID START year=222 loaded=true") stage=1
            if (stage==1 && entry ~ /^EON PIXEL MAP DETAIL seed=87867631 y[0-9]+ /) {
                split(entry, fields, " ")
                detail_year=substr(fields[6], 2)+0
                if (detail_year>=222) stage=2
            }
            if (stage==2 && entry=="EON PIXEL MAP BAKED seed=87867631 year=" detail_year) stage=3
        }
        END { exit (stage!=3) }
    ' "$log"
}

reload_gate_self_test() (
    local launch='EON ANDROID START year=222 loaded=true'
    local detail='EON PIXEL MAP DETAIL seed=87867631 y222 tiles=86400'
    local baked='EON PIXEL MAP BAKED seed=87867631 year=222'
    fixture() {
        local pid=$1 line
        shift
        for line in "$@"; do
            printf '12-20 14:12:18.389  %s  2569 D defold  : DEBUG:SCRIPT: %s\n' "$pid" "$line"
        done
    }
    # Reproduce the archived green check: old bakes and a new process
    # logging saved-world startup, but without one new globe frame.
    if { fixture 2256 "$detail" "$baked" "$baked" "$baked"; fixture 2548 "$launch"; } |
        reload_map_after /dev/stdin 4 2548; then exit 1; fi
    if { fixture 2548 "$launch"; fixture 2256 "$detail" "$baked"; } |
        reload_map_after /dev/stdin 0 2548; then exit 1; fi
    if fixture 2548 "$launch" "$baked" "$detail" | reload_map_after /dev/stdin 0 2548; then exit 1; fi
    if fixture 2548 "$launch" "$detail" "$baked" | reload_map_after /dev/stdin 1 2548; then exit 1; fi
    if fixture 2548 'EON ANDROID START year=221 loaded=true' "$detail" "$baked" |
        reload_map_after /dev/stdin 0 2548; then exit 1; fi
    if fixture 2548 "$launch" "$detail" 'EON PIXEL MAP BAKED seed=1 year=222' |
        reload_map_after /dev/stdin 0 2548; then exit 1; fi
    if fixture 2548 "$launch" 'EON PIXEL MAP DETAIL seed=87867631 y221 tiles=86400' "$baked" |
        reload_map_after /dev/stdin 0 2548; then exit 1; fi
    if fixture 2548 "$launch" "$detail" 'EON PIXEL MAP BAKED seed=87867631 year=223' |
        reload_map_after /dev/stdin 0 2548; then exit 1; fi
    { fixture 2256 "$detail" "$baked"; fixture 2548 "$launch" "$detail" "$baked"; } |
        reload_map_after /dev/stdin 2 2548 || exit 1
    # The legacy-clock fixture may advance while the same saved world is
    # being baked. Both render markers must agree, not mimic the load year.
    fixture 2548 "$launch" 'EON PIXEL MAP DETAIL seed=87867631 y224 tiles=86400' \
        'EON PIXEL MAP BAKED seed=87867631 year=224' | reload_map_after /dev/stdin 0 2548 || exit 1
)

if ! reload_gate_self_test; then echo "Pixel reload log gate regression" >&2; exit 1; fi
if [[ ${1:-} == --self-test-reload ]]; then
    echo "Pixel reload gate self-test passed"
    exit 0
fi

if [[ ${1:-} == --self-test-relief ]]; then
    python3 "$(dirname "$0")/check_pixel_relief.py" --self-test
    exit 0
fi
if [[ ${1:-} == --self-test-ground ]]; then
    python3 -B "$(dirname "$0")/check_pixel_ground.py" --self-test
    exit 0
fi

apk=$(realpath "$1")
out=$(realpath -m "$2")
package=com.magral.eon.smoke
expect_ground_cull=false
expect_relief=false
expect_continuous_ground=false
for opt in "${@:3}"; do
    case "$opt" in
        '') ;;
        --expect-ground-cull) expect_ground_cull=true ;;
        --expect-relief) expect_relief=true ;;
        --expect-continuous-ground) expect_continuous_ground=true ;;
        *) echo "Unknown Pixel map test option: $opt" >&2; exit 2 ;;
    esac
done
if "$expect_relief"; then python3 "$(dirname "$0")/check_pixel_relief.py" --self-test; fi
if "$expect_continuous_ground"; then
    "$expect_relief" && "$expect_ground_cull" || { echo "Ground probe requires existing relief and cull proof"; exit 2; }
    python3 -B "$(dirname "$0")/check_pixel_ground.py" --self-test
fi
mkdir -p "$out"
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure anr_show_background 0
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell wm size 1080x2400
adb shell wm density 160
adb install "$apk"
activity=$(adb shell cmd package resolve-activity --brief "$package" | tr -d '\r' | tail -n 1)
[[ "$activity" == "$package/"* ]]

adb logcat -c
# Keep timestamps and faults, but drop the per-frame emulator GPU/audio flood.
adb logcat -v threadtime -s defold:D EONPixelSmoke:I AndroidRuntime:E ActivityManager:W libc:F DEBUG:F > "$out/runtime.log" &
log_pid=$!
# Pin the post-recreation game PID, never infer it from whatever is running at failure.
capture_pid=''
dump_input_diagnostics() {
    local collector=stopped current rc=0
    if kill -0 "$log_pid" 2>/dev/null; then collector=running; fi
    current=$(timeout 4s adb shell pidof "$package" 2>/dev/null | tr -d '\r') || current=''
    printf 'collector=%s\ncapture_pid=%s\ncurrent_pid=%s\n' \
        "$collector" "$capture_pid" "$current" > "$out/capture-status.txt"
    if [[ "$capture_pid" =~ ^[0-9]+$ && "$current" == "$capture_pid" ]]; then
        # Diagnostic only. Do not repair runtime.log, retry input or change the exit code.
        timeout 8s adb logcat -d --pid="$capture_pid" -v threadtime -s defold:D \
            > "$out/failure-pid-buffer.log" 2> "$out/failure-pid-buffer.stderr" || rc=$?
        printf 'buffer_exit=%s\n' "$rc" >> "$out/capture-status.txt"
    else
        printf 'buffer=skipped_unconfirmed_process\n' >> "$out/capture-status.txt"
    fi
}
dump_on_exit() {
    local rc=$?
    if (( rc != 0 )); then dump_input_diagnostics || true; fi
    kill "$log_pid" 2>/dev/null || true
    if (( rc != 0 )); then
        adb exec-out screencap -p > "$out/failure.png" || true
        tail -n 100 "$out/runtime.log" || true
    fi
}
trap dump_on_exit EXIT
wait_log() {
    local marker=$1 timeout=${2:-100} until
    until=$((SECONDS + timeout))
    until grep -Fq "$marker" "$out/runtime.log"; do
        if (( SECONDS >= until )); then echo "Missing marker: $marker"; return 1; fi
        sleep 1
    done
}
# Missing proof is pending (exit 1), a contradictory or failed proof
# aborts immediately (exit 2). Never accept the previous activity/PID.
wait_relief() {
    local phase=$1 seconds=$2 phase_after=$3 destination=$4
    local deadline=$((SECONDS + seconds)) result rc
    while true; do
        if result=$(python3 "$(dirname "$0")/check_pixel_relief.py" "$phase" "$out/runtime.log" \
            "$capture_pid" "$relief_base_start" "$phase_after"); then
            printf '%s\n' "$result" > "$destination"
            return 0
        else
            rc=$?
            if ((rc!=1)); then return "$rc"; fi
        fi
        if (( SECONDS >= deadline )); then echo "Missing native relief evidence: $phase"; return 1; fi
        if ! kill -0 "$log_pid" 2>/dev/null || [[ "$(timeout 4s adb shell pidof "$package" | tr -d '\r')" != "$capture_pid" ]]; then
            echo "Map process or log collector changed while waiting for relief"; return 1
        fi
        sleep 1
    done
}
# The first API 35 theme update may recreate the game activity.
sleep 8
adb shell am start -W -n "$activity"
wait_log "EON ANDROID LAYOUT 1200x540"
wait_log "EON PIXEL MAP BAKED seed=87867631" 160
wait_log "EON ANDROID MATURE year=222 " 200
capture_pid=$(timeout 4s adb shell pidof "$package" | tr -d '\r') || capture_pid=''
sleep 2
adb exec-out screencap -p > "$out/orbit.png"

# Same photographed controls as the 20:9 test; scale to screenshot resolution.
read -r px py rx ry zx zy cx cy people_x people_y back_x back_y mx my bx by fx fy heat_x heat_y from_x to_x drag_y < <(python3 - "$out/orbit.png" <<'PY'
import struct
import sys
with open(sys.argv[1], 'rb') as image:
    header = image.read(24)
assert header[:8] == b'\x89PNG\r\n\x1a\n'
w, h = struct.unpack('>II', header[16:24])
assert w * 9 == h * 20, (w, h)
print(*(round(x*w/2400) if i%2 == 0 else round(x*h/1080)
        for i, x in enumerate([2200,54,923,536,1543,978,1870,768,2008,270,184,140,
                               1056,978,638,978,2012,878,102,308])),
      round(1190*w/2400), round(520*w/2400), round(590*h/1080))
PY
)
wait_for_game_focus() {
    local focus deadline=$((SECONDS + 45))
    while ((SECONDS < deadline)); do
        focus=$(adb shell dumpsys window displays | grep -m1 'mCurrentFocus=' || true)
        case "$focus" in
            *"$package/"*) return 0 ;;
            *'Application Not Responding: com.android.launcher3'*) adb shell am force-stop com.android.launcher3 ;;
            *'Application Not Responding: com.google.android.apps.nexuslauncher'*) adb shell am force-stop com.google.android.apps.nexuslauncher ;;
            *'Application Not Responding: Quickstep'*) adb shell am force-stop com.android.launcher3 ;;
        esac
        sleep 1
    done
    echo "Game did not receive focus: ${focus:-unknown}"
    return 1
}
wait_for_game_focus
adb shell dumpsys window displays | grep 'mCurrentFocus=' > "$out/focus.txt"
# If the world reached a Creator fork during boot, close the modal using
# its normal «Не вмешиваться» option before driving the camera.
if grep -Fq 'EON ANDROID CREATOR MODAL paused=true' "$out/runtime.log"; then
    adb shell input tap "$cx" "$cy"
    wait_log 'EON ANDROID CREATOR RESUMED' 20
fi
adb shell input tap "$px" "$py"
sleep 2
if grep -F 'EON ANDROID CREATOR' "$out/runtime.log" | tail -n 1 | grep -Eq 'MODAL paused|CREATOR SCENE'; then
    adb shell input tap "$cx" "$cy"
    wait_log 'EON ANDROID CREATOR RESUMED' 20
    adb shell input tap "$px" "$py"
    sleep 2
fi
relief_base_start=$(wc -l < "$out/runtime.log")
for attempt in 1 2 3; do
    wait_for_game_focus
    adb shell input tap "$rx" "$ry"
    sleep 3
    if grep -Fq "EON ANDROID REGION index=59" "$out/runtime.log"; then break; fi
done
wait_log "EON ANDROID REGION index=59" 10
if "$expect_relief"; then
    wait_relief base 30 "$relief_base_start" "$out/relief-base-proof.json"
    wait_for_game_focus
fi
adb exec-out screencap -p > "$out/selected.png"
if "$expect_relief"; then
    python3 "$(dirname "$0")/check_pixel_relief.py" base "$out/runtime.log" "$capture_pid" \
        "$relief_base_start" "$relief_base_start" > "$out/relief-base-proof.json"
fi
# Only markers emitted after this command, from the same game process, can
# acknowledge a layer switch. A bake from the previous layer is not proof.
map_layer_after() {
    local after=$1 pid=$2 layer=$3 marker=$4
    awk -v after="$after" -v pid="$pid" -v layer="$layer" -v marker="$marker" '
        NR>after && $3==pid && $5=="D" && $6=="defold" {
            if ($0 ~ /DEBUG:SCRIPT: EON ANDROID LAYER /) {
                active=($NF==layer); ready=0
            }
            if ($0 ~ /DEBUG:SCRIPT: EON ANDROID VIEW / && $0 !~ /EON ANDROID VIEW map($| )/) {
                active=0; ready=0
            }
            if (active && marker!="" && index($0, marker)) ready=1
        }
        END { exit !(active && (marker=="" || ready)) }
    ' "$out/runtime.log"
}
wait_for_map_layer() {
    local after=$1 pid=$2 layer=$3 marker=$4 deadline=$((SECONDS + $5))
    until map_layer_after "$after" "$pid" "$layer" "$marker"; do
        if (( SECONDS >= deadline )); then return 1; fi
        sleep 1
    done
}
ensure_map_process() {
    local pid=$1
    wait_for_game_focus &&
        [[ "$(adb shell pidof "$package" | tr -d '\r')" == "$pid" ]] ||
        { echo "Map process stopped, restarted, or lost focus"; return 1; }
}
tap_map_temperature() {
    local biome_start=$1 pid=$2 heat_start=$3 attempt kind
    local ready='EON ANDROID PLANET CONTROLS rebuilt layer=biome '
    for attempt in 1 2; do
        if map_layer_after "$heat_start" "$pid" temperature ""; then return 0; fi
        ensure_map_process "$pid" || return 1
        # The second attempt is a real, ordinary tap, only while Biomes are
        # still active and its controls were rebuilt after our return.
        if ! map_layer_after "$biome_start" "$pid" biome "$ready"; then
            if map_layer_after "$heat_start" "$pid" temperature ""; then return 0; fi
            echo "Biomes controls are no longer active; not tapping Heat"
            return 1
        fi
        kind=initial; if (( attempt == 2 )); then kind=fallback; fi
        adb shell log -p i -t EONPixelSmoke "HEAT_INPUT_${kind}_tap_${heat_x}_${heat_y}"
        adb shell input tap "$heat_x" "$heat_y"
        if wait_for_map_layer "$heat_start" "$pid" temperature "" 8; then return 0; fi
        if (( attempt == 1 )); then
            adb exec-out screencap -p > "$out/temperature-first-tap.png"
        fi
    done
    echo "Missing fresh marker: EON ANDROID LAYER temperature"
    return 1
}

map_pid=$(adb shell pidof "$package" | tr -d '\r')
[[ "$map_pid" =~ ^[0-9]+$ ]]
# Use the actual focused renderer, not an earlier raw migration line. The
# screenshot must leave the preceding Biomes frame before tapping the control.
wait_migration_paint() {
    local after=$1 focus=$2 deadline=$((SECONDS + 25)) painted
    until painted=$(python3 "$(dirname "$0")/check_pixel_migration.py" "$out/runtime.log" \
        "$map_pid" "$migration_start" "$after" "$focus"); do
        if (( SECONDS >= deadline )); then
            echo "Missing native migration paint: focus=$focus" >&2
            return 1
        fi
        sleep 1
    done
    printf '%s\n' "$painted"
}

[[ "$capture_pid" == "$map_pid" ]]
ensure_map_process "$map_pid"
migration_start=$(wc -l < "$out/runtime.log")
adb shell input tap "$mx" "$my"
global_year=$(wait_migration_paint "$migration_start" 0)
for _ in {1..10}; do
    ensure_map_process "$map_pid"
    adb exec-out screencap -p > "$out/migration.png"
    if ! cmp -s "$out/selected.png" "$out/migration.png"; then break; fi
    sleep .5
done
if cmp -s "$out/selected.png" "$out/migration.png"; then
    echo "Migration still displays the preceding Biomes frame" >&2
    exit 1
fi
# No blind toggle retry: an unobserved first tap could already be focused.
ensure_map_process "$map_pid"
[[ "$(wait_migration_paint "$migration_start" 0)" == "$global_year" ]]
focus_start=$(wc -l < "$out/runtime.log")
adb shell input tap "$fx" "$fy"
focused_year=$(wait_migration_paint "$focus_start" 59)
[[ "$global_year" == "$focused_year" ]]
ensure_map_process "$map_pid"
adb exec-out screencap -p > "$out/migration-focused.png"
for _ in {1..10}; do
    if ! cmp -s "$out/migration.png" "$out/migration-focused.png"; then break; fi
    sleep .5
    ensure_map_process "$map_pid"
    adb exec-out screencap -p > "$out/migration-focused.png"
done
if cmp -s "$out/migration.png" "$out/migration-focused.png"; then
    echo "Focused migration still displays the preceding all-world frame" >&2
    exit 1
fi
ensure_map_process "$map_pid"
[[ "$(wait_migration_paint "$focus_start" 59)" == "$focused_year" ]]
biome_start=$(wc -l < "$out/runtime.log")
adb shell input tap "$bx" "$by"
wait_for_map_layer "$biome_start" "$map_pid" biome 'EON ANDROID PLANET CONTROLS rebuilt layer=biome ' 25 ||
    { echo "Biomes controls did not rebuild after leaving Migration"; exit 1; }
if "$expect_relief"; then
    # The same bounded 2-ms worker has already started in Migration. It
    # must finish on this paused owner; no extra seed or geometry rebuild.
    wait_relief ready 300 "$biome_start" "$out/relief-ready-proof.json"
    ensure_map_process "$map_pid"
fi
adb exec-out screencap -p > "$out/temperature-entry.png"
if "$expect_relief"; then
    python3 "$(dirname "$0")/check_pixel_relief.py" ready "$out/runtime.log" "$map_pid" \
        "$relief_base_start" "$biome_start" --images "$out/selected.png" "$out/temperature-entry.png" \
        > "$out/relief-orbit-proof.json"
fi

# The same orbit, on a visible themed control with no old CPU raster.
heat_start=$(wc -l < "$out/runtime.log")
tap_map_temperature "$biome_start" "$map_pid" "$heat_start"
wait_for_map_layer "$heat_start" "$map_pid" temperature 'EON PIXEL MAP BAKED seed=87867631 ' 25 ||
    { echo "Heat did not bake on the native globe"; exit 1; }
if "$expect_relief"; then wait_relief theme 25 "$heat_start" "$out/relief-theme-proof.json"; fi
adb exec-out screencap -p > "$out/temperature.png"
biome_return_start=$(wc -l < "$out/runtime.log")
adb shell input tap "$bx" "$by"
wait_for_map_layer "$biome_return_start" "$map_pid" biome 'EON PIXEL MAP BAKED seed=87867631 ' 25 ||
    { echo "Themed globe did not return to native Biomes"; exit 1; }
if "$expect_relief"; then wait_relief ready 25 "$biome_return_start" "$out/relief-theme-return-proof.json"; fi
adb exec-out screencap -p > "$out/temperature-return.png"
ground_start=$(wc -l < "$out/runtime.log")
adb shell input tap "$zx" "$zy"
wait_log "EON PIXEL APPROACH seed=87867631"
wait_log "EON PIXEL OVERLAP"
wait_log "EON PIXEL GROUND" 150
if "$expect_ground_cull"; then
    # The proof belongs to this process and descent, not a stale earlier
    # approach, a generic ground marker, or the feature flag alone.
    awk -v after="$ground_start" -v pid="$map_pid" '
        NR>after && $3==pid && $5=="D" && $6=="defold" && match($0, /DEBUG:SCRIPT: EON PIXEL /) {
            line=substr($0, RSTART + length("DEBUG:SCRIPT: ")); sub(/\r$/, "", line)
            if (line ~ /^EON PIXEL APPROACH seed=87867631 /) stage=1
            if (stage==1 && line=="EON PIXEL CULL SUBMITTED seed=87867631 depth=1 color=1") stage=2
            if (stage==2 && line ~ /^EON PIXEL GROUND lift=/) found=1
        }
        END { exit !found }
    ' "$out/runtime.log" || { echo "Missing marker: this descent did not submit guarded depth and color"; exit 1; }
fi
# The existing stage is already rendering. Wait only for this exact
# serial's actual ground presentation, not any additional mesh/shot.
wait_ground_probe() {
    local phase=$1 after=$2 destination=$3 deadline=$((SECONDS + 12)) result rc
    while true; do
        if result=$(python3 -B "$(dirname "$0")/check_pixel_ground.py" "$phase" "$out/runtime.log" \
            "$map_pid" "$ground_start" "$after" "$out/relief-theme-return-proof.json"); then
            [[ "$(timeout 4s adb shell pidof "$package" | tr -d '\r')" == "$map_pid" ]] || return 1
            printf '%s\n' "$result" > "$destination"; return 0
        else
            rc=$?
            if ((rc!=1)); then return "$rc"; fi
        fi
        if (( SECONDS >= deadline )); then echo "Missing native opt-in ground proof: $phase"; return 1; fi
        if ! kill -0 "$log_pid" 2>/dev/null || [[ "$(timeout 4s adb shell pidof "$package" | tr -d '\r')" != "$map_pid" ]]; then
            echo "Map process or collector changed during ground proof"; return 1
        fi
        sleep 1
    done
}
wait_log "sector=59 id=settlement_7 pop=" 30
sleep 2
if "$expect_continuous_ground"; then
    wait_ground_probe center "$ground_start" "$out/continuous-ground-center-proof.json"
fi
adb exec-out screencap -p > "$out/ground.png"
# Open the settlement from the resident portrait, not the existing bottom
# button, then return to the same grounded map before exercising the swipe.
settlement_start=$(wc -l < "$out/runtime.log")
adb shell input tap "$people_x" "$people_y"
wait_log "EON ANDROID SETTLEMENT LOCAL region=59 from=map" 30
wait_log "EON ANDROID VIEW settlement" 20
# The API35 software emulator rendered the paused settlement at ~2 frames/s:
# 256 bounded worker slices consumed 127 seconds in 8058412. Wait for the
# actual mask in the SAME process, world and year, not a stale READY marker.
# No production CPU budget change or acceptance on a temporary fallback.
civic_valley_ready() {
    awk -v after="$settlement_start" -v pid="$map_pid" '
        NR>after && $3==pid && $5=="D" && $6=="defold" && match($0, /DEBUG:SCRIPT: EON ANDROID /) {
            line=substr($0,RSTART+length("DEBUG:SCRIPT: ")); sub(/\r$/, "", line)
            if (line=="EON ANDROID VIEW settlement") opened=1
            if (opened && line ~ /^EON ANDROID CIVIC VALLEY QUEUE seed=87867631 region=59 selected=59 year=[0-9]+ /) {
                split(line,a,"year="); split(a[2],b," "); year=b[1]; stage=1
            }
            if (stage==1 && line=="EON ANDROID CIVIC VALLEY START seed=87867631 region=59") stage=2
            if (stage==2 && line ~ /^EON ANDROID CIVIC VALLEY COMPLETE seed=87867631 region=59 .* bytes=786432 ok=true$/) stage=3
            if (stage==3 && line=="EON ANDROID CIVIC VALLEY UPLOAD seed=87867631 region=59 result=true state_ready=true revision_match=true") stage=4
            if (stage==4 && line=="EON ANDROID CIVIC VALLEY READY seed=87867631 region=59 year=" year) found=1
            if (opened && line=="EON ANDROID VIEW map") found=0
        }
        END { exit !found }
    ' "$out/runtime.log"
}
deadline=$((SECONDS + 360))
until civic_valley_ready; do
    if (( SECONDS >= deadline )); then echo "Missing marker: this process did not complete and present the r59 civic valley within 360s"; exit 1; fi
    if [[ "$(adb shell pidof "$package" | tr -d '\r')" != "$map_pid" ]]; then echo "Game restarted while building the civic valley"; exit 1; fi
    sleep 2
done
adb exec-out screencap -p > "$out/settlement.png"
adb shell input tap "$back_x" "$back_y"
deadline=$((SECONDS + 30))
until awk '/EON ANDROID VIEW settlement/ {opened=1} opened && /EON ANDROID VIEW map/ {found=1} END {exit !found}' "$out/runtime.log"; do
    if (( SECONDS >= deadline )); then echo "Did not return from settlement to the map"; exit 1; fi
    sleep 1
done
# Exercise Android's real touch path, moving past the centre chunk instead
# of merely checking that a stationary camera can return.
patch_event_after() {
    local after=$1 pid=$2 pattern=$3
    awk -v after="$after" -v pid="$pid" -v pattern="$pattern" '
        NR>after && $3==pid && $5=="D" && $6=="defold" && match($0, /DEBUG:SCRIPT: EON PATCH /) {
            entry=substr($0, RSTART+length("DEBUG:SCRIPT: ")); sub(/\r$/, "", entry)
            if (entry ~ pattern) found=1
        }
        END { exit !found }
    ' "$out/runtime.log"
}
wait_for_cross_chunk() {
    local after=$1 pid=$2 soft=$((SECONDS + 75)) hard=$((SECONDS + 150)) extended=0
    while ! patch_event_after "$after" "$pid" '^EON PATCH WINDOW cx=1 cz=0$'; do
        if (( SECONDS >= soft )); then
            if ! patch_event_after "$after" "$pid" '^EON PATCH CHUNK key=2:(-1|0|1)$'; then
                echo "Missing marker: EON PATCH WINDOW cx=1 cz=0 (no fresh forward strip chunk)"
                return 1
            fi
            if [[ -z "$pid" || "$(adb shell pidof "$package" | tr -d '\r')" != "$pid" ]]; then
                echo "Missing marker: EON PATCH WINDOW cx=1 cz=0 (game process stopped or restarted)"
                return 1
            fi
            if (( SECONDS >= hard )); then
                echo "Missing marker: EON PATCH WINDOW cx=1 cz=0 (forward strip incomplete after 150s)"
                return 1
            fi
            if (( ! extended )); then
                echo "Surface swipe uploaded part of the forward strip; allowing the same window up to 150s."
                extended=1
            fi
        fi
        sleep 1
    done
}
swipe_start=$(wc -l < "$out/runtime.log")
swipe_pid=$(adb shell pidof "$package" | tr -d '\r')
[[ "$swipe_pid" =~ ^[0-9]+$ ]] || { echo "Did not identify one game process before the surface swipe"; exit 1; }
for attempt in 1 2 3 4; do
    wait_for_game_focus
    adb shell input swipe "$from_x" "$drag_y" "$to_x" "$drag_y" 900
    sleep 2
    if patch_event_after "$swipe_start" "$swipe_pid" '^EON PATCH WINDOW cx=1 cz=0$'; then break; fi
done
adb exec-out screencap -p > "$out/pan-progress.png"
wait_for_cross_chunk "$swipe_start" "$swipe_pid"
if "$expect_continuous_ground"; then
    [[ "$swipe_pid" == "$map_pid" ]]
    wait_ground_probe pan "$swipe_start" "$out/continuous-ground-pan-proof.json"
fi
adb exec-out screencap -p > "$out/panned.png"
relief_return_start=$(wc -l < "$out/runtime.log")
adb shell input tap "$zx" "$zy"
wait_log "EON PIXEL RETURN OUTLINE"
wait_log "EON PIXEL ORBIT lat="
if "$expect_relief"; then
    wait_relief return 30 "$relief_return_start" "$out/relief-panned-return-proof.json"
    ensure_map_process "$map_pid"
fi
sleep 2
adb exec-out screencap -p > "$out/return.png"
if "$expect_continuous_ground"; then
    python3 -B "$(dirname "$0")/check_pixel_ground.py" pan "$out/runtime.log" \
        "$map_pid" "$ground_start" "$swipe_start" "$out/relief-theme-return-proof.json" \
        --return-and-images "$out/relief-panned-return-proof.json" "$out/ground.png" "$out/panned.png" \
        > "$out/continuous-ground-native-proof.json"
fi
# Exercise the saved-world path of the same installed EON app.
reload_start=$(wc -l < "$out/runtime.log")
adb shell am force-stop "$package"
adb shell am start -W -n "$activity"
wait_for_game_focus
reload_pid=$(adb shell pidof "$package" | tr -d '\r')
[[ "$reload_pid" =~ ^[0-9]+$ && "$reload_pid" != "$map_pid" ]] ||
    { echo "Did not identify a fresh EON process after restart"; exit 1; }
capture_pid=$reload_pid
# Allow the same cold-map budget as at first launch, not the orbit-return time.
reload_deadline=$((SECONDS + 160))
until reload_map_after "$out/runtime.log" "$reload_start" "$reload_pid"; do
    if (( SECONDS >= reload_deadline )); then
        echo "No fresh saved-world start, detail upload and globe bake in restarted process"
        exit 1
    fi
    sleep 1
done
ensure_map_process "$reload_pid"
adb exec-out screencap -p > "$out/reloaded.png"
python3 - "$out/runtime.log" "$focused_year" <<'PY'
import re
import sys
log = open(sys.argv[1], encoding='utf-8', errors='replace').read()
coords = r'lat=(-?\d+\.\d+) lon=(-?\d+\.\d+)'
down = re.search(r'EON PIXEL APPROACH seed=87867631 year=\d+ sector=59 ' + coords, log)
up = re.search(r'EON PIXEL ORBIT ' + coords, log)
ascend = re.search(r'EON PIXEL ASCEND ' + coords + r' x=(-?\d+\.\d+) z=(-?\d+\.\d+)', log)
assert down and ascend and up, "Did not return from the panned position"
start_lat, start_lon = map(float, down.groups())
final_lat, final_lon, x, z = map(float, ascend.groups())
lat, lon = map(float, up.groups())
longitude_delta = lambda a, b: abs((a-b+180)%360-180)
assert x>50 and abs(z)<5 and longitude_delta(start_lon,final_lon)>1, (down[0],ascend[0])
assert abs(final_lat-lat)<.02 and longitude_delta(final_lon,lon)<.02, (ascend[0],up[0])
mature = re.search(r'EON ANDROID MATURE year=222 societies=(\d+) settlements=(\d+)', log)
assert mature and int(mature[1]) >= 2 and int(mature[2]) >= 2, "Fixture must have several active communities"
town = re.search(r'EON PIXEL TOWN seed=87867631 year=(\d+) sector=59 id=settlement_7 pop=([\d.]+) modules=(\d+) rooted=true', log)
assert town and int(town[1]) >= 222 and float(town[2]) > 0 and int(town[3]) > 0, "Surface lacks actual populated settlement"
# The native render trace already validated both route sets in the same PID.
assert sys.argv[2] == re.search(r"year=(\d+)", down[0])[1], "Viewing layers advanced the paused world"
theme = log.split("EON ANDROID LAYER temperature", 1)[1].split("EON ANDROID LAYER biome", 1)[0]
assert "EON ANDROID MAP CACHE" not in theme, "Themed map used the old raster"
view_year = re.search(r"year=(\d+)", down[0])[1]
assert set(re.findall(r"EON PIXEL MAP BAKED seed=87867631 year=(\d+)", theme)) == {view_year}, \
    "Native theme was not baked on the same paused world"
assert not re.search(r'(EON PIXEL MAP FALLBACK|ERROR:(SCRIPT|GUI|RESOURCE|RENDER|CRASH))', log)
print("Default EON map: real migration and its region filter, settlement opening, cross-chunk touch and return, mature save reloaded.")
PY
