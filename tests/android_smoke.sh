#!/usr/bin/env bash
set -euo pipefail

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
capture_landscape() {
    local path=$1
    for attempt in {1..15}; do
        adb exec-out screencap -p > "$path"
        if python3 - "$path" <<'PY'
import struct
import sys
try:
    with open(sys.argv[1], 'rb') as image:
        header = image.read(24)
    width, height = struct.unpack('>II', header[16:24])
    sys.exit(0 if header[:8] == b'\x89PNG\r\n\x1a\n' and width > height else 1)
except (OSError, struct.error, IndexError):
    sys.exit(1)
PY
        then
            return 0
        fi
        sleep 1
    done
    echo "The game display did not settle into landscape mode"
    return 1
}
start_capture() {
    stop_capture
    adb logcat -c
    # Preserve device timestamps to distinguish time to the first
    # matching detailed globe from recurring GUI update and slice times.
    adb logcat -v threadtime -v epoch > "$reports/$phase.log" &
    logcat_pid=$!
}
phase=setup
trap stop_capture EXIT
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
    grep -E "EON |ERROR:(SCRIPT|GUI|RESOURCE|GAMESYS|CRASH)" "$reports/$phase.log" | tail -n 65 || true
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
            if (( matches >= count )); then return 0; fi
            sleep 1
        done
        sleep 1
    done
    echo "Missing runtime marker after repeated input: $pattern (expected count $count, tap $x,$y)"
    adb exec-out screencap -p > "$reports/$phase-input-failure.png" || true
    stop_capture
    grep -E "EON |ERROR:(SCRIPT|GUI|RESOURCE|GAMESYS|CRASH)" "$reports/$phase.log" | tail -n 65 || true
    return 1
}

# API 35 can destroy the native activity while applying its first theme after
# sys.boot_completed. Wait for a stable overlay snapshot before launching EON.
wait_for_emulator_theme() {
    local deadline=$((SECONDS + 35)) prev="" now="" focus="" stable=0
    while ((SECONDS < deadline)); do
        now=$(adb shell cmd overlay list --user 0 | tr -d '\r' | LC_ALL=C sort)
        focus=$(adb shell dumpsys window displays | grep -m1 'mCurrentFocus=' || true)
        if [[ "$focus" == *'Application Not Responding: com.android.launcher3'* ]]; then
            adb shell am force-stop com.android.launcher3
            stable=0
        elif [[ -n "$now" && "$now" == "$prev" && "$focus" == *launcher* ]]; then
            stable=$((stable+1))
            if ((stable >= 4)); then return 0; fi
        else
            stable=0
        fi
        prev=$now
        sleep 1
    done
    printf '%s\n' "$now" > "$reports/$phase-emulator-overlays.txt"
    printf '%s\n' "$focus" > "$reports/$phase-emulator-focus.txt"
    echo "The fresh Android emulator theme did not settle before EON launch"
    return 1
}

run() {
    phase=$1
    local viewport=$2 start_year=$3 loaded=$4 save_year=$5 logical_width=$6
    adb shell am force-stop "$package"
    adb shell wm size "$viewport"
    adb shell wm density 160
    if [[ "$loaded" == "false" ]]; then wait_for_emulator_theme; else sleep 2; fi
    start_capture
    adb shell am start -W -n "$activity"
    wait_log "EON ANDROID START year=$start_year loaded=$loaded" 1 150
    wait_log "EON OBSERVATORY READY" 1 150
    wait_log "EON ANDROID LAYOUT ${logical_width}x540" 1 30
    if [[ "$loaded" == "false" ]]; then
        wait_log "EON ANDROID MATURE year=100 " 1 180
    fi
    wait_for_game_focus
    wait_log "EON ANDROID PERF paused=false" 1 180
    wait_log "EON ANDROID FRAME mode="
    sleep 1
    capture_landscape "$reports/$phase-map.png"
    grep -Eq 'EON ANDROID PERF paused=false gui_calls=[1-9][0-9]* .* sim_steps=[1-9][0-9]*' \
        "$reports/$phase.log"
    local profile_status=0
    python3 - "$reports/$phase.log" <<'PY' || profile_status=$?
import re
import sys

lines = open(sys.argv[1], encoding="utf-8", errors="replace").read().splitlines()
profiles = [line for line in lines if "EON ANDROID PERF paused=false " in line]
if not profiles:
    raise SystemExit("missing active GUI profile")
match = re.search(r"gui_calls=(\d+) gui_ms=([0-9.]+)", profiles[-1])
if not match or int(match.group(1)) < 1:
    raise SystemExit("invalid active GUI profile")
frame = next((re.search(r"FRAME mode=(live|accelerated|mixed) samples=180 "
                        r"p95_ms=([0-9.]+) p99_ms=([0-9.]+) lua_heap_kib=([0-9.]+)", line)
              for line in reversed(lines) if "FRAME mode=" in line), None)
if not frame or not 0 < float(frame.group(2)) <= float(frame.group(3)):
    raise SystemExit("invalid active frame timing sample")
calls, elapsed_ms = int(match.group(1)), float(match.group(2))
average_ms = elapsed_ms / calls
print(f"Android GUI update average: {average_ms:.1f} ms")
if average_ms > 60:
    print(f"planetary surface updates exceed the 60 ms smoke budget: {average_ms:.1f} ms", file=sys.stderr)
    sys.exit(61)
PY
    # Keep the performance verdict, but capture both visual layouts even
    # when the emulator misses the budget. Other profile errors are fatal.
    if [[ "$profile_status" == 61 ]]; then
        surface_budget_failed=1
    elif (( profile_status != 0 )); then
        return "$profile_status"
    fi
    read -r y pause_x worlds_x worlds_y slot1_x slot2_x slot_y creator_x modal_x modal_y civilization_x founder_x founder_y species_details_x species_details_y technology_x history_x outcome_x species_layer_x species_layer_y migration_layer_x seed_center_x seed_digit_y seed_backspace_x seed_action_y seed_create_x audio_x audio_y audio_toggle_y settings_back_y history_card_x history_card_y history_back_x history_back_y outcome_detail_x outcome_detail_y settlement_x settlement_y settlement_back_x settlement_back_y release_check_y region_x region_y tree_focus_x tree_focus_y migration_focus_x migration_focus_y science_x science_y diplomacy_x diplomacy_y region_open_x region_open_y region_back_y city_region_back_x city_region_x city_region_y city_open_y tree_atlas_x tree_card_x tree_card_y civ_mode_x civ_mode_y overview_x overview_y polar_x polar_y civ_city_region_x civ_city_region_y cold_region_x cold_region_y < <(python3 - "$reports/$phase-map.png" "$logical_width" <<'PY'
import math
import struct
import sys

with open(sys.argv[1], 'rb') as image:
    header = image.read(24)
assert header[:8] == b'\x89PNG\r\n\x1a\n', "screencap did not return PNG"
width, height = struct.unpack('>II', header[16:24])
assert width > height, (width, height)
logical_width = int(sys.argv[2])
scale = min(width / logical_width, height / 540)
def x(value):
    return round(width / 2 + (value - logical_width / 2) * scale)

def y(value):
    return round(height / 2 + (value - 270) * scale)

def gui_y(value):
    # Defold GUI is bottom-up; adb input and screencap rows are top-down.
    return y(540 - value)

margin = max(14, logical_width * 0.018)
right = logical_width - margin - 48
nav_left = margin + 92
column = (right - 238 - 144 - nav_left) / 7
console = column >= 50
tab_width = min(78, column) if console else 63 - 48 / 7
tabs = nav_left if console else right - tab_width * 7 - 62
archive_button = right - 184 if console else tabs - 61
settings_button = right - 103 if console else margin + 258
def tab(index):
    return x(tabs + (index - 0.5) * tab_width)

archive_card = ((logical_width - margin * 4)*.75 - logical_width*.054) / 3
map_area = logical_width * .67
map_width = min(map_area, min(540 * .68, map_area * .59) * 1.76)
map_left = margin + (map_area - map_width) / 2
layer_y = 51
globe_min_y, globe_max_y = layer_y + 17, 540 - 49
overview_y_center = (globe_min_y + globe_max_y) / 2
full_diameter = min(map_area - 24, (globe_max_y - globe_min_y - 32) * 8 / 7)
wide = max(0, min(1, (logical_width / 540 - 1.80) / .42))
previous_diameter = min(map_area - 73, 540 * (.992 + wide * .039))
planet_diameter = min(map_area - 57, 540 * (1.10 + wide * .088))
planet_y = globe_max_y - planet_diameter / 2 - 2
civ_diameter = min(map_width * .72, map_width / 1.76 * 1.18, (486 - 84) / 1.035)
civ_planet_y = (486 + 84) / 2
# Rotate the targets around the close-view globe center, not the
# screen center. The overview and thematic/civilization layers stay north-up.
planet_x = map_left + map_width / 2 - (planet_diameter - previous_diameter) / 2 - (4 + wide * 7)
roll = math.radians(-15)
def close_point(dx,dy):
    return (planet_x+dx*math.cos(roll)-dy*math.sin(roll),
        planet_y+dx*math.sin(roll)+dy*math.cos(roll))

# Center of row 4, column 8 (region 56), away from an edge or another control.
region_x,region_y = close_point(-planet_diameter / 32 * (1-(1/8)**2)**.5,planet_diameter / 16)
city_x,city_y = close_point(2.5 * planet_diameter / 16 * (1-(1/8)**2)**.5,-planet_diameter / 16)
cold_x,cold_y = close_point(-5.5 * planet_diameter / 16 * (1-(7/8)**2)**.5,7 * planet_diameter / 16)
species_layer = map_left + map_width / 2
modal_width = min(logical_width * .88, 1080)
free_choice = logical_width / 2 + (modal_width - 36) / 3
side_left = margin + map_area + 28
side_width = max(180, logical_width - map_area - 2*margin - 28)
founder_x = side_left + side_width * .10 + 17
civ_scene_bottom = 540 - 100 - 540 * .263
founder_y = civ_scene_bottom - 79 + 1
# Tap below the transient Android status bar, inside either settings layout.
settings_tap_y = 27
print(y(28), x(right - 30), x(archive_button), y(28),
      x(margin * 2 + archive_card / 2), x(margin * 2 + archive_card * 1.5 + logical_width*.018), y(413),
      tab(7), x(free_choice), y(368), tab(3), x(founder_x), gui_y(founder_y), x(side_left + side_width / 2), gui_y(75), tab(4), tab(5), tab(6),
      x(species_layer), gui_y(layer_y), x(species_layer + 104), x(logical_width / 2), gui_y(540 * .40),
      x(logical_width / 2 - 145), gui_y(540 * .29), x(logical_width / 2 + 145), x(settings_button), y(settings_tap_y), gui_y(270 + 82), gui_y(270 - 148),
      x(margin + (logical_width - 2*margin - 42)/8), gui_y(310), x(logical_width/2), gui_y(59), x(logical_width - margin - 80), gui_y(540 - 76 - 28),
      x(side_left + side_width / 2), gui_y(civ_scene_bottom - 37),
      x(margin + 80), gui_y(540 - 70), gui_y(79), x(region_x), gui_y(region_y), x(map_left + map_width / 2), y(114), x(side_left + side_width / 2), gui_y(101), x(margin + 68), y(78), x(side_left + side_width / 2), gui_y(47),
      x(side_left + side_width / 2), gui_y(540 - 70 - 164), gui_y(58), x(logical_width/2-131),
      x(city_x), gui_y(city_y), gui_y(73),
      x(map_left + map_width - 12 - 75), x(map_left + 12 + (map_width - 24) * .375), gui_y(325), x(side_left + side_width / 2), gui_y(540 - 117),
      x(margin + map_area - 55), gui_y(layer_y),
      x(map_left + map_width / 2 - 7.5 * full_diameter / 16 * (1-(7/8)**2)**.5),
      gui_y(overview_y_center + 7 * full_diameter / 16),
      x(map_left + map_width / 2 + 2.5 * civ_diameter / 16 * (1-(1/8)**2)**.5),
      gui_y(civ_planet_y - civ_diameter / 16),
      x(cold_x),gui_y(cold_y))
PY
)
    # Exercise the actual settings controls in both layouts and persistence across app restart.
    tap_and_wait "$audio_x" "$audio_y" "EON ANDROID VIEW settings"
    capture_landscape "$reports/$phase-audio.png"
    if [[ "$loaded" == "true" ]]; then
        wait_log "EON ANDROID AUDIO INITIAL enabled=false"
        tap_and_wait "$seed_center_x" "$audio_toggle_y" "EON ANDROID AUDIO SETTINGS enabled=true saved=true"
    else
        wait_log "EON ANDROID AUDIO INITIAL enabled=true"
        wait_log "EON ANDROID AUDIO BIOME"
    fi
    if grep -Fq "EON ANDROID RELEASE CHECK REQUEST" "$reports/$phase.log"; then
        echo "Version check ran before the explicit tap" >&2
        return 1
    fi
    tap_and_wait "$seed_center_x" "$release_check_y" "EON ANDROID RELEASE CHECK available 9.0.0"
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-release-check.png"
    local navigation
    navigation=$(grep -Fc "EON ANDROID VIEW map" "$reports/$phase.log" || true)
    tap_and_wait "$seed_center_x" "$settings_back_y" "EON ANDROID SETTINGS RETURN map"
    wait_log "EON ANDROID VIEW map" "$((navigation + 1))"
    if [[ "$loaded" == "false" ]]; then
        # The seeded world at maturity has a live settlement in row 5, column 11.
        tap_and_wait "$city_region_x" "$city_region_y" "EON ANDROID REGION index=75"
        tap_and_wait "$region_open_x" "$region_open_y" "EON ANDROID PANORAMA region=75 biome=ocean"
        wait_log "EON ANDROID OCEAN DETAIL region=75 pixels=768x224" 1 50
        capture_landscape "$reports/$phase-ocean-panorama.png"
        navigation=$(grep -Fc "EON ANDROID VIEW map" "$reports/$phase.log" || true)
        tap_and_wait "$city_region_back_x" "$region_back_y" "EON ANDROID VIEW map" "$((navigation + 1))"
        tap_and_wait "$region_open_x" "$city_open_y" "EON ANDROID SETTLEMENT LOCAL region=75 from=map"
        capture_landscape "$reports/$phase-city-from-map.png"
        navigation=$(grep -Fc "EON ANDROID VIEW map" "$reports/$phase.log" || true)
        tap_and_wait "$settlement_back_x" "$settlement_back_y" "EON ANDROID VIEW map" "$((navigation + 1))"
    fi
    tap_and_wait "$region_x" "$region_y" "EON ANDROID REGION index=56"
    # The input marker precedes render/swap: capture the selected forest, not the preceding card.
    sleep .5
    capture_landscape "$reports/$phase-region-pick.png"
    tap_and_wait "$region_open_x" "$region_open_y" "EON ANDROID PANORAMA region=56"
    # Check live navigation above, then freeze this actual save while the
    # art worker builds a single version. A generic fallback is not a pass.
    tap_and_wait "$pause_x" "$y" "EON ANDROID PAUSED true"
    if ! wait_log "EON ANDROID FOREST DETAIL region=56 pixels=768x224" 1 50; then
        grep -E 'PANORAMA DETAIL (SCENE|QUEUED|PROGRESS)|FOREST DETAIL ERROR' "$reports/$phase.log" | tail -n 25 || true
        capture_landscape "$reports/$phase-region-detail-missing.png" || true
        return 1
    fi
    capture_landscape "$reports/$phase-region-panorama.png"
    navigation=$(grep -Fc "EON ANDROID VIEW map" "$reports/$phase.log" || true)
    tap_and_wait "$seed_center_x" "$region_back_y" "EON ANDROID VIEW map" "$((navigation + 1))"
    # The boot capture is diagnostic; verify the complete Planet card
    # after returning from the panorama while the same region is paused.
    # This is the capture deadline, not the measured GUI budget. The
    # software GPU sometimes takes over 115 s on the wide native raster
    # while the worker is still progressing. Keep the 16:9 route unchanged.
    local habitat_capture_wait=115
    if [[ "$phase" == "landscape-20x9" ]]; then habitat_capture_wait=155; fi
    wait_log "EON ANDROID HABITAT PAUSED region=56 pixels=608x352" 1 "$habitat_capture_wait"
    capture_landscape "$reports/$phase-native-habitat-map.png"
    if [[ "$loaded" == "false" ]]; then
        # The card binding alone does not prove that the close globe has
        # completed. Use the same paused scene, not a second Android run.
        wait_log "EON ANDROID ORBITAL VISIBLE key=1:1466206:" 1 155
        wait_log "EON ANDROID ORBITAL DETAIL pixels=864x864" 1 5
        capture_landscape "$reports/$phase-orbital-detail.png"
    fi
    tap_and_wait "$pause_x" "$y" "EON ANDROID PAUSED false"
    tap_and_wait "$species_layer_x" "$species_layer_y" "EON ANDROID LAYER species"
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-species-layer.png"
    tap_and_wait "$migration_layer_x" "$species_layer_y" "EON ANDROID LAYER migration"
    # The input marker precedes render/swap; let the onscreen layer settle like other tabs.
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-migration.png"
    tap_and_wait "$migration_focus_x" "$migration_focus_y" "EON ANDROID MIGRATION FOCUS true region=56"
    sleep 1
    capture_landscape "$reports/$phase-migration-region.png"
    tap_and_wait "$migration_focus_x" "$migration_focus_y" "EON ANDROID MIGRATION FOCUS false region=56"
    tap_and_wait "$civilization_x" "$y" "EON ANDROID VIEW civilization"
    wait_log "EON ANDROID CIVILIZATION PANORAMA "
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-civilization.png"
    grep -Eq 'EON ANDROID CIVILIZATION PANORAMA region=[0-9]+ biome=[a-z]+ population=[1-9][0-9]* height=389' "$reports/$phase.log"
    tap_and_wait "$civ_mode_x" "$civ_mode_y" "EON ANDROID CIVILIZATION MAP true"
    local city_picks
    city_picks=$(grep -Fc "EON ANDROID REGION index=75" "$reports/$phase.log" || true)
    tap_and_wait "$civ_city_region_x" "$civ_city_region_y" "EON ANDROID REGION index=75" "$((city_picks + 1))"
    capture_landscape "$reports/$phase-civilization-map.png"
    tap_and_wait "$civ_mode_x" "$civ_mode_y" "EON ANDROID CIVILIZATION MAP false"
    tap_and_wait "$diplomacy_x" "$diplomacy_y" "EON ANDROID VIEW diplomacy"
    wait_log "EON ANDROID DIPLOMACY "
    capture_landscape "$reports/$phase-diplomacy.png"
    local council_views
    council_views=$(grep -Fc "EON ANDROID VIEW civilization" "$reports/$phase.log")
    tap_and_wait "$settlement_back_x" "$settlement_back_y" "EON ANDROID VIEW civilization" "$((council_views + 1))"
    # The 16:9 path has already opened a local settlement from the map.
    # Require a fresh view so a dropped tap cannot pass on that earlier marker.
    local settlement_views
    settlement_views=$(grep -Fc "EON ANDROID VIEW settlement" "$reports/$phase.log" || true)
    tap_and_wait "$settlement_x" "$settlement_y" "EON ANDROID VIEW settlement" "$((settlement_views + 1))"
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-settlement.png"
    local city_views
    city_views=$(grep -Fc "EON ANDROID VIEW civilization" "$reports/$phase.log")
    tap_and_wait "$settlement_back_x" "$settlement_back_y" "EON ANDROID VIEW civilization" "$((city_views + 1))"
    tap_and_wait "$founder_x" "$founder_y" "EON ANDROID FOUNDER SPECIES"
    wait_log "EON ANDROID VIEW tree"
    wait_log "EON ANDROID TREE PORTRAITS "
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-evolution.png"
    tap_and_wait "$tree_focus_x" "$tree_focus_y" "EON ANDROID TREE FOCUS true"
    wait_log "EON ANDROID TREE FAMILY nodes="
    capture_landscape "$reports/$phase-evolution-family.png"
    tap_and_wait "$tree_focus_x" "$tree_focus_y" "EON ANDROID TREE FOCUS false"
    tap_and_wait "$species_details_x" "$species_details_y" "EON ANDROID SPECIES DETAILS true"
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-species-details.png"
    tap_and_wait "$species_details_x" "$species_details_y" "EON ANDROID SPECIES DETAILS false"
    tap_and_wait "$tree_atlas_x" "$tree_focus_y" "EON ANDROID TREE ATLAS true"
    capture_landscape "$reports/$phase-lineage-atlas.png"
    tap_and_wait "$tree_card_x" "$tree_card_y" "EON ANDROID TREE PICK id="
    capture_landscape "$reports/$phase-lineage-picked.png"
    tap_and_wait "$tree_atlas_x" "$tree_focus_y" "EON ANDROID TREE ATLAS false"
    tap_and_wait "$technology_x" "$y" "EON ANDROID VIEW technology"
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-technology.png"
    tap_and_wait "$science_x" "$science_y" "EON ANDROID VIEW science"
    wait_log "EON ANDROID SCIENCE SCENE region="
    capture_landscape "$reports/$phase-science.png"
    tap_and_wait "$history_x" "$y" "EON ANDROID VIEW history"
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-history.png"
    tap_and_wait "$history_card_x" "$history_card_y" "EON ANDROID HISTORY EVENT "
    adb exec-out screencap -p > "$reports/$phase-history-event.png"
    tap_and_wait "$history_back_x" "$history_back_y" "EON ANDROID HISTORY LIST"
    tap_and_wait "$outcome_x" "$y" "EON ANDROID VIEW outcome" 1
    wait_log "EON ANDROID OUTCOME PORTRAIT seed="
    adb exec-out screencap -p > "$reports/$phase-outcome.png"
    tap_and_wait "$outcome_detail_x" "$outcome_detail_y" "EON ANDROID OUTCOME DETAILS true"
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-outcome-details.png"
    tap_and_wait "$outcome_detail_x" "$outcome_detail_y" "EON ANDROID OUTCOME DETAILS false"
    local pause_count resume_count idle_count frame_count
    pause_count=$(grep -Fc "EON ANDROID PAUSED true" "$reports/$phase.log" || true)
    resume_count=$(grep -Fc "EON ANDROID PAUSED false" "$reports/$phase.log" || true)
    idle_count=$(grep -Fc "EON ANDROID PERF paused=true gui_calls=0 gui_ms=0.00 sim_steps=0 sim_ms=0.00" "$reports/$phase.log" || true)
    frame_count=$(grep -Fc "EON ANDROID FRAME mode=paused samples=60" "$reports/$phase.log" || true)
    tap_and_wait "$pause_x" "$y" "EON ANDROID PAUSED true" "$((pause_count + 1))"
    wait_log "EON ANDROID PERF paused=true gui_calls=0 gui_ms=0.00 sim_steps=0 sim_ms=0.00" "$((idle_count + 1))"
    wait_log "EON ANDROID FRAME mode=paused samples=60" "$((frame_count + 1))"
    if [[ "$loaded" == "true" ]]; then
        tap_and_wait "$pause_x" "$y" "EON ANDROID PAUSED false" "$((resume_count + 1))"
    fi
    tap_and_wait "$creator_x" "$y" "EON ANDROID CREATOR MODAL paused=true"
    wait_log "EON ANDROID CREATOR SCENE region=1 biome="
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-creator.png"
    if [[ "$loaded" == "true" ]]; then
        tap_and_wait "$modal_x" "$modal_y" "EON ANDROID CREATOR RESUMED"
    else
        tap_and_wait "$modal_x" "$modal_y" "EON ANDROID CREATOR CLOSED PAUSED"
        tap_and_wait "$pause_x" "$y" "EON ANDROID PAUSED false" "$((resume_count + 1))"
    fi
    wait_log "EON ANDROID AUDIO EFFECT creator"
    if [[ "$loaded" != "true" ]]; then
        # A settings redraw can log the view more than once. Require a new entry
        # rather than letting an old marker satisfy this navigation check.
        local settings_seen
        settings_seen=$(grep -Fc "EON ANDROID VIEW settings" "$reports/$phase.log" || true)
        tap_and_wait "$audio_x" "$audio_y" "EON ANDROID VIEW settings" "$((settings_seen + 1))"
        tap_and_wait "$seed_center_x" "$audio_toggle_y" "EON ANDROID AUDIO SETTINGS enabled=false saved=true"
    fi
    tap_and_wait "$worlds_x" "$worlds_y" "EON ANDROID VIEW worlds" 1
    sleep 1
    adb exec-out screencap -p > "$reports/$phase-worlds.png"
    if [[ "$loaded" == "true" ]]; then
        # The first pass already created this slot; test that Android reopens it after restart.
        tap_and_wait "$slot2_x" "$slot_y" "EON ANDROID WORLD slot=2 seed=77 "
    else
        tap_and_wait "$slot2_x" "$slot_y" "EON ANDROID VIEW worlds" 2
        capture_landscape "$reports/$phase-seed-editor.png"
        # Empty slots open the seed editor with the previous world's seed prefilled.
        for _ in {1..10}; do tap_game "$seed_backspace_x" "$seed_action_y"; done
        tap_game "$seed_center_x" "$seed_digit_y"
        tap_game "$seed_center_x" "$seed_digit_y"
        tap_and_wait "$seed_create_x" "$seed_action_y" "EON ANDROID WORLD slot=2 seed=77 "
    fi
    sleep 1 # Let the newly selected world render before opening the archive again.
    if [[ "$loaded" == "true" ]]; then
        # Evidence from a different seed, using the existing world-switch
        # route. This is the live globe, not a substitute for the paused detail.
        capture_landscape "$reports/$phase-alternate-world-map.png"
        # Seed 77's region 3 is alpine, not a fixture that forces a biome.
        # Replace the previous steppe capture; leave the route count unchanged.
        local alternate_pauses cold_picks alternate_habitats
        alternate_pauses=$(grep -Fc "EON ANDROID PAUSED true" "$reports/$phase.log" || true)
        cold_picks=$(grep -Fc "EON ANDROID REGION index=3" "$reports/$phase.log" || true)
        alternate_habitats=$(grep -Fc "EON ANDROID HABITAT PAUSED region=3 pixels=608x352" "$reports/$phase.log" || true)
        tap_and_wait "$pause_x" "$y" "EON ANDROID PAUSED true" "$((alternate_pauses + 1))"
        tap_and_wait "$cold_region_x" "$cold_region_y" "EON ANDROID REGION index=3" "$((cold_picks + 1))"
        wait_log "EON ANDROID HABITAT PAUSED region=3 pixels=608x352" "$((alternate_habitats + 1))" 125
        capture_landscape "$reports/$phase-alpine-habitat-detail.png"
        wait_log "EON ANDROID ORBITAL VISIBLE key=2:77:" 1 155
        capture_landscape "$reports/$phase-alternate-orbital-detail.png"
    fi
    local alternate
    alternate=$(sed -n 's/.*EON ANDROID WORLD slot=2 seed=\([0-9]*\) .*/\1/p' "$reports/$phase.log")
    [[ "$alternate" == "77" ]]
    if [[ -z "$alternate_seed" ]]; then alternate_seed=$alternate; fi
    [[ "$alternate" == "$alternate_seed" ]]
    local world_views
    world_views=$(grep -Fc "EON ANDROID VIEW worlds" "$reports/$phase.log" || true)
    tap_and_wait "$worlds_x" "$worlds_y" "EON ANDROID VIEW worlds" "$((world_views + 1))"
    tap_and_wait "$slot1_x" "$slot_y" "EON ANDROID WORLD slot=1 seed=1466206 "
    wait_log "EON ANDROID SAVED year=$save_year slot=1"
    if [[ "$loaded" == "true" ]]; then
        # The existing reload route ends on the live biome map. Verify one
        # bounded detail worker on Android without repeating the route in 16:9.
        local pauses forest_picks orbital_uploads habitat_queue habitat_uploads
        pauses=$(grep -Fc "EON ANDROID PAUSED true" "$reports/$phase.log" || true)
        forest_picks=$(grep -Fc "EON ANDROID REGION index=56" "$reports/$phase.log" || true)
        orbital_uploads=$(grep -Fc "EON ANDROID ORBITAL VISIBLE key=1:1466206:" "$reports/$phase.log" || true)
        habitat_queue=$(grep -Fc "EON ANDROID HABITAT QUEUED region=56" "$reports/$phase.log" || true)
        habitat_uploads=$(grep -Fc "EON ANDROID HABITAT PAUSED region=56 pixels=608x352" "$reports/$phase.log" || true)
        tap_and_wait "$pause_x" "$y" "EON ANDROID PAUSED true" "$((pauses + 1))"
        tap_and_wait "$region_x" "$region_y" "EON ANDROID REGION index=56" "$((forest_picks + 1))"
        # Same as the first world and the alpine route: the selected card
        # renders first on pause. Measure the globe wait only after that
        # job, without relaxing either performance budget or the capture.
        # A disturbance can retain the legacy scene instead of queuing art.
        if [[ $(grep -Fc "EON ANDROID HABITAT QUEUED region=56" "$reports/$phase.log" || true) -gt "$habitat_queue" ]]; then
            wait_log "EON ANDROID HABITAT PAUSED region=56 pixels=608x352" "$((habitat_uploads + 1))" 115
        fi
        wait_log "EON ANDROID ORBITAL VISIBLE key=1:1466206:" "$((orbital_uploads + 1))" 155
        sleep .5
        capture_landscape "$reports/$phase-orbital-detail.png"
        # Check the alternative framing after capturing the forest in its
        # undisturbed state; these extra inputs must not advance that fixture.
        tap_and_wait "$overview_x" "$overview_y" "EON ANDROID PLANET OVERVIEW true"
        tap_and_wait "$polar_x" "$polar_y" "EON ANDROID REGION index=1"
        capture_landscape "$reports/$phase-orbital-overview.png"
        tap_and_wait "$overview_x" "$overview_y" "EON ANDROID PLANET OVERVIEW false"
        forest_picks=$(grep -Fc "EON ANDROID REGION index=56" "$reports/$phase.log" || true)
        tap_and_wait "$region_x" "$region_y" "EON ANDROID REGION index=56" "$((forest_picks + 1))"
        local live_globes live_habitats
        live_globes=$(grep -Fc "EON ANDROID ORBITAL LIVE key=1:1466206:" "$reports/$phase.log" || true)
        live_habitats=$(grep -Fc "EON ANDROID HABITAT LIVE region=56 pixels=608x352" "$reports/$phase.log" || true)
        tap_and_wait "$pause_x" "$y" "EON ANDROID ORBITAL LIVE key=1:1466206:" "$((live_globes + 1))"
        if [[ $(grep -Fc "EON ANDROID HABITAT QUEUED region=56" "$reports/$phase.log" || true) -gt "$habitat_queue" ]]; then
            wait_log "EON ANDROID HABITAT LIVE region=56 pixels=608x352" "$((live_habitats + 1))" 60
        fi
        capture_landscape "$reports/$phase-orbital-live.png"
    fi
    adb shell am force-stop "$package"
    sleep 1
    stop_capture
    if grep -Eq 'ERROR:(SCRIPT|GUI|RESOURCE|GAMESYS|CRASH)|EON (.*SAVE ERROR|SAVE BLOCKED)|EON ORBITAL DETAIL ERROR|ANR in com[.]magral[.]eon[.]smoke' "$reports/$phase.log"; then
        tail -n 150 "$reports/$phase.log"
        return 1
    fi
    grep -E 'EON ANDROID (START|FPS|FRAME|VIEW|SAVED|PERF|PAUSED|WORLD)' "$reports/$phase.log"
}

alternate_seed=""
surface_budget_failed=0
run landscape-16x9 540x960 0 false 110 960
# Switching worlds may save a later checkpoint than the periodic autosave.
resume_year=$(sed -n  \
    -e 's/.*EON ANDROID SAVED year=\([0-9]*\) slot=1.*/\1/p'  \
    -e 's/.*EON ANDROID WORLD slot=1 seed=[0-9]* year=\([0-9]*\).*/\1/p'  \
    "$reports/landscape-16x9.log" | sort -n | tail -n 1)
[[ "$resume_year" =~ ^[0-9]+$ ]]
next_save=$(( (resume_year / 10 + 1) * 10 ))
run landscape-20x9 720x1600 "$resume_year" true "$next_save" 1200
if (( surface_budget_failed )); then
    echo "Android surface performance budget exceeded; visual evidence was still captured." >&2
    exit 1
fi
