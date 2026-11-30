#!/usr/bin/env bash
set -Eeuo pipefail

apk=$(realpath "$1")
reports=$(realpath -m "$2")
package=com.magral.eon.smoke
mkdir -p "$reports"
logcat_pid=""
stop_capture() {
    if [[ -n "$logcat_pid" ]]; then
        kill "$logcat_pid" 2>/dev/null || true
        wait "$logcat_pid" 2>/dev/null || true
        logcat_pid=""
    fi
}
capture() { :; }
start_capture() {
    stop_capture
    adb logcat -c
    adb logcat -v brief > "$reports/$phase.log" &
    logcat_pid=$!
}
phase=setup
trap stop_capture EXIT
trap 'status=$?; echo "Android smoke failed at line ${BASH_LINENO[0]}: ${BASH_COMMAND} (exit $status)" >&2; exit "$status"' ERR
# Keep launcher/system ANR dialogs from covering the game on this disposable emulator.
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure anr_show_background 0
# The Android fullscreen tutorial takes focus on first launch of a fresh emulator.
adb shell settings put secure immersive_mode_confirmations confirmed
adb install "$apk"
activity=$(adb shell cmd package resolve-activity --brief "$package" | tr -d '\r' | tail -n 1)
[[ "$activity" == "$package/"* ]]

wait_log() {
    local pattern=$1 count=${2:-1} timeout=${3:-70}
    local deadline=$((SECONDS + timeout))
    while (( SECONDS < deadline )); do
        capture
        if (( $(grep -Fc "$pattern" "$reports/$phase.log" || true) >= count )); then return; fi
        sleep 1
    done
    echo "Missing runtime marker: $pattern"
    stop_capture
    tail -n 150 "$reports/$phase.log"
    grep -E 'EON ANDROID|EON OBSERVATORY|EON CREATOR|EON SAVE' "$reports/$phase.log" | tail -n 100 >&2 || true
    return 1
}


wait_for_game_focus() {
    local deadline=$((SECONDS + 45))
    local focus
    while (( SECONDS < deadline )); do
        focus=$(adb shell dumpsys window displays | grep -m1 'mCurrentFocus=' || true)
        case "$focus" in
            *'Application Not Responding: com.android.launcher3'*)
                adb shell am force-stop com.android.launcher3 ;;
            *'Application Not Responding: com.google.android.apps.nexuslauncher'*)
                adb shell am force-stop com.google.android.apps.nexuslauncher ;;
            *"$package/"*) return 0 ;;
        esac
        sleep 1
    done
    echo "The game did not receive input focus: ${focus:-unknown window}"
    return 1
}

tap_game() {
    wait_for_game_focus
    adb shell input tap "$@"
}

tap_and_wait() {
    local x=$1 y=$2 pattern=$3 count=${4:-1}
    local attempt deadline matches
    for attempt in 1 2 3; do
        tap_game "$x" "$y"
        deadline=$((SECONDS + 8))
        while (( SECONDS < deadline )); do
            matches=$(grep -Fc "$pattern" "$reports/$phase.log" || true)
            if (( matches >= count )); then
                # Let Defold render the scene_dirty update before sending another tap.
                sleep 1
                return 0
            fi
            sleep 1
        done
        sleep 1
    done
    echo "Missing runtime marker after repeated input: $pattern"
    stop_capture
    tail -n 150 "$reports/$phase.log"
    grep -E 'EON ANDROID (TOUCH|HIT|SEED)' "$reports/$phase.log" | tail -n 80 >&2 || true
    return 1
}

run() {
    phase=$1
    local viewport=$2 start_year=$3 loaded=$4 save_year=$5 logical_width=$6
    adb shell am force-stop "$package"
    adb shell wm size "$viewport"
    adb shell wm density 160
    sleep 2
    start_capture
    adb shell am start -W -n "$activity"
    wait_log "EON ANDROID START year=$start_year loaded=$loaded" 1 150
    wait_log "EON OBSERVATORY READY" 1 150
    wait_log "EON ANDROID LAYOUT ${logical_width}x540" 1 30
    wait_log "EON ANDROID PLANET TEXTURE width=640 height=352" 1 60
    wait_for_game_focus
    local screenshot=$reports/$phase-planet.png
    local capture_attempt=0 screenshot_size=0
    while (( capture_attempt < 8 )); do
        sleep 1
        adb exec-out screencap -p > "$screenshot"
        screenshot_size=$(stat -c%s "$screenshot")
        if (( screenshot_size > 20000 )); then break; fi
        capture_attempt=$((capture_attempt + 1))
    done
    if (( capture_attempt >= 8 )); then
        echo "Planet screenshot stayed blank after texture-ready marker: $phase ($screenshot_size bytes)"
        return 1
    fi
    if [[ "$loaded" == "false" ]]; then
        wait_log "EON ANDROID MATURE year=100 " 1 180
    fi
    wait_for_game_focus
    read -r y pause_x worlds_x worlds_y slot1_x slot2_x slot_y creator_x modal_x modal_y civilization_x tree_x technology_x history_x outcome_x settings_x migration_layer_x species_layer_x species_layer_y seed_center_x seed_digit_y seed_backspace_x seed_action_y seed_create_x exit_x exit_y exit_cancel_x exit_confirm_x exit_modal_y < <(python3 - "$logical_width" "$viewport" <<'PY'
import sys

logical_width = int(sys.argv[1])
viewport_width, viewport_height = map(int, sys.argv[2].split("x"))
width, height = viewport_height, viewport_width
scale = min(width / logical_width, height / 540)
def x(value):
    return round(width / 2 + (value - logical_width / 2) * scale)

def y(value):
    return round(height / 2 + (value - 270) * scale)

margin = max(14, logical_width * 0.018)
right = logical_width - margin - 48
tab_width = 63 - 48 / 8
tabs = right - tab_width * 8 - 62 - 54 - 6
def tab(index):
    return x(tabs + (index - 0.5) * tab_width)

archive_card = (logical_width - margin * 4 - logical_width * .036) / 3
map_area = logical_width * .67
map_width = min(map_area, min(540 * .68, map_area * .59) * 1.76)
map_left = margin + (map_area - map_width) / 2
species_layer = map_left + 4.5 * (map_width - 10) / 9
migration_layer = map_left + 5.5 * (map_width - 10) / 9
modal_width = min(logical_width * .88, 1080)
free_choice = logical_width / 2 + (modal_width - 36) / 3
print(y(28), x(right - 30), x(tabs - 61), y(16),
      x(margin * 2 + archive_card / 2), x(logical_width / 2), y(413),
      tab(7), x(free_choice), y(368), tab(3), tab(2), tab(4), tab(5), tab(6), tab(8),
      x(migration_layer), x(species_layer), y(467), x(logical_width / 2), y(540 - 216),
      x(logical_width / 2 - 145), y(540 - 156), x(logical_width / 2 + 145),
      x(right - 90), y(28), x(logical_width / 2 - 116),
      x(logical_width / 2 + 116), y(540 - (270 - 64)))
PY
)
    tap_and_wait "$migration_layer_x" "$species_layer_y" "EON ANDROID LAYER migration"
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-migration.png"
    test -s "$reports/$phase-migration.png"
    echo "Saved virtual migration screenshot: $reports/$phase-migration.png"
    tap_and_wait "$species_layer_x" "$species_layer_y" "EON ANDROID LAYER species"
    sleep 1
    tap_and_wait "$civilization_x" "$y" "EON ANDROID VIEW civilization"
    sleep 1
    tap_and_wait "$tree_x" "$y" "EON ANDROID VIEW tree"
    sleep 1
    tap_and_wait "$technology_x" "$y" "EON ANDROID VIEW technology"
    sleep 1
    tap_and_wait "$history_x" "$y" "EON ANDROID VIEW history"
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-history.png"
    test -s "$reports/$phase-history.png"
    echo "Saved virtual history screenshot: $reports/$phase-history.png"
    tap_and_wait "$outcome_x" "$y" "EON ANDROID VIEW outcome" 1
    sleep 1
    tap_and_wait "$settings_x" "$y" "EON ANDROID VIEW settings"
    tap_and_wait "$pause_x" "$y" "EON ANDROID PAUSED true"
    tap_and_wait "$pause_x" "$y" "EON ANDROID PAUSED false"
    tap_and_wait "$creator_x" "$y" "EON ANDROID CREATOR MODAL paused=true"
    sleep 1
    tap_and_wait "$modal_x" "$modal_y" "EON ANDROID CREATOR RESUMED"
    tap_and_wait "$worlds_x" "$worlds_y" "EON ANDROID VIEW worlds" 1
    sleep 1
    local previous_texture_builds
    previous_texture_builds=$(grep -Fc "EON ANDROID PLANET TEXTURE width=640 height=352" "$reports/$phase.log" || true)
    if [[ -z "$alternate_seed" ]]; then
        tap_and_wait "$slot2_x" "$slot_y" "EON ANDROID SEED EDITOR slot=2 value=1466206"
        # Wait for each rendered state: GUI input is ignored while scene_dirty is true.
        local seed_entry=1466206
        while [[ -n "$seed_entry" ]]; do
            seed_entry=${seed_entry%?}
            if [[ -z "$seed_entry" ]]; then
                tap_and_wait "$seed_backspace_x" "$seed_action_y" "EON ANDROID SEED ENTRY empty"
            else
                tap_and_wait "$seed_backspace_x" "$seed_action_y" "EON ANDROID SEED ENTRY value=$seed_entry"
            fi
        done
        tap_and_wait "$seed_center_x" "$seed_digit_y" "EON ANDROID SEED ENTRY value=7"
        tap_and_wait "$seed_center_x" "$seed_digit_y" "EON ANDROID SEED ENTRY value=77"
        tap_and_wait "$seed_create_x" "$seed_action_y" "EON ANDROID WORLD slot=2 seed=77 "
        local alternate
        alternate=$(sed -n 's/.*EON ANDROID WORLD slot=2 seed=\([0-9]*\) .*/\1/p' "$reports/$phase.log")
        [[ "$alternate" == "77" ]]
        alternate_seed=$alternate
    else
        tap_and_wait "$slot2_x" "$slot_y" "EON ANDROID WORLD slot=2 seed=$alternate_seed "
    fi
    wait_log "EON ANDROID PLANET TEXTURE width=640 height=352" "$((previous_texture_builds + 1))" 60
    local seed_screenshot="$reports/$phase-planet-seed-${alternate_seed}.png"
    adb exec-out screencap -p > "$seed_screenshot"
    [[ $(stat -c%s "$seed_screenshot") -gt 20000 ]]
    echo "Saved alternate-seed planet screenshot: $seed_screenshot"
    tap_and_wait "$worlds_x" "$worlds_y" "EON ANDROID VIEW worlds" 2
    tap_and_wait "$slot1_x" "$slot_y" "EON ANDROID WORLD slot=1 seed=1466206 "
    wait_log "EON ANDROID SAVED year=$save_year slot=1"
    tap_and_wait "$exit_x" "$exit_y" "EON ANDROID EXIT OPEN"
    adb exec-out screencap -p > "$reports/$phase-exit-confirm.png"
    test -s "$reports/$phase-exit-confirm.png"
    tap_and_wait "$exit_cancel_x" "$exit_modal_y" "EON ANDROID EXIT CANCELLED"
    tap_and_wait "$exit_x" "$exit_y" "EON ANDROID EXIT OPEN" 2
    tap_and_wait "$exit_confirm_x" "$exit_modal_y" "EON ANDROID EXIT saved=true year="
    local exit_deadline=$((SECONDS + 20))
    while [[ -n "$(adb shell pidof "$package" | tr -d '\r')" ]] && (( SECONDS < exit_deadline )); do
        sleep 1
    done
    [[ -z "$(adb shell pidof "$package" | tr -d '\r')" ]]
    adb shell am force-stop "$package"
    sleep 1
    stop_capture
    if grep -Eq 'ERROR:(SCRIPT|GUI|RESOURCE|GAMESYS|CRASH)|EON (.*SAVE ERROR|SAVE BLOCKED)|ANR in com[.]magral[.]eon[.]smoke' "$reports/$phase.log"; then
        tail -n 150 "$reports/$phase.log"
        return 1
    fi
    grep -E 'EON ANDROID (START|VIEW|SAVED|PAUSED|WORLD|EXIT)' "$reports/$phase.log"
}

alternate_seed=""
run landscape-16x9 540x960 0 false 110 960
# Switching worlds may save a later checkpoint than the periodic autosave.
resume_year=$(sed -n  \
    -e 's/.*EON ANDROID SAVED year=\([0-9]*\) slot=1.*/\1/p'  \
    -e 's/.*EON ANDROID EXIT saved=true year=\([0-9]*\).*/\1/p' \
    -e 's/.*EON ANDROID WORLD slot=1 seed=[0-9]* year=\([0-9]*\).*/\1/p'  \
    "$reports/landscape-16x9.log" | sort -n | tail -n 1)
[[ "$resume_year" =~ ^[0-9]+$ ]]
next_save=$(( (resume_year / 10 + 1) * 10 ))
run landscape-20x9 720x1600 "$resume_year" true "$next_save" 1200
