#!/usr/bin/env bash
# Isolated Android emulator, real UI; no personal device and no artifact containing the slot.
set -euo pipefail
out=$(realpath "$1")
report=$(realpath -m "$2")
[[ ${GITHUB_ACTIONS:-} == true && "$out/" == "${RUNNER_TEMP:?}/"* ]]
pkg=com.magral.eon.archiveproof
mkdir -p "$report"
[[ "$(adb get-state)" == device ]]
[[ "$(adb shell getprop ro.kernel.qemu | tr -d '\r')" == 1 || "$(adb shell getprop ro.boot.qemu | tr -d '\r')" == 1 ]]
# Reuse proven layout, make the app full screen on a disposable Android 35 runner.
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure anr_show_background 0
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell wm size 1080x2400
adb shell wm density 160
adb install "$out/actual-bin/EON/EON.apk"
activity=$(adb shell cmd package resolve-activity --brief "$pkg" | tr -d '\r' | tail -n 1)
[[ "$activity" == "$pkg/"* ]]
phase=setup
pid=
finish() {
    local rc=$?
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
    if (( rc != 0 )); then
        adb exec-out screencap -p > "$report/failure-$phase.png" || true
        tail -n 45 "$out/$phase.raw" 2>/dev/null || true
    fi
    # Export markers and screenshots only, never raw save/APK/full system log.
    { grep -F 'EON FAMILY FIXTURE OK' "$out/fixture.log" || true
      for stage in setup first reload; do
          [[ -f "$out/$stage.raw" ]] || continue
          echo "[$stage]"
          grep -E 'EON ANDROID START|OBSERVATORY READY|ANDROID LAYOUT|ANDROID VIEW history|FIGURES PAGE|FIGURE LIKENESS|FIGURE EPOCH GALLERY|SAVE BLOCKED|ERROR:(SCRIPT|GUI|RESOURCE|GAMESYS|CRASH)' "$out/$stage.raw" || true
      done
    } > "$report/markers.txt"
}
trap finish EXIT
log_start() {
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
    phase=$1; adb logcat -c
    adb logcat -v brief > "$out/$phase.raw" & pid=$!
}
wait_log() {
    local marker=$1 timeout=${2:-45} deadline
    deadline=$((SECONDS + timeout))
    until grep -Fq "$marker" "$out/$phase.raw"; do
        if (( SECONDS >= deadline )); then echo "Missing marker ($phase): $marker"; return 1; fi
        sleep 1
    done
}
wait_focus() {
    local until=$((SECONDS+45)) focus
    while ((SECONDS < until)); do
        focus=$(adb shell dumpsys window displays | grep -m1 'mCurrentFocus=' || true)
        case "$focus" in
            *"$pkg/"*) return 0 ;;
            *'Application Not Responding: com.android.launcher3'*) adb shell am force-stop com.android.launcher3 ;;
            *'Application Not Responding: com.google.android.apps.nexuslauncher'*) adb shell am force-stop com.google.android.apps.nexuslauncher ;;
        esac
        sleep 1
    done
    echo "Expected activity focus missing: $focus"; return 1
}
# Let AOSP first-launch appearance settle before any game activity.
sleep 8
log_start setup
adb shell am start -W -n "$activity"
wait_log "EON ANDROID START year=0 loaded=false" 140
wait_focus
adb shell am force-stop "$pkg"
mapfile -t paths < <(adb shell run-as "$pkg" find . -type f -name eon_world | tr -d '\r')
[[ ${#paths[@]} == 1 && "${paths[0]}" =~ ^\./[a-zA-Z0-9._/-]*eon_world$ ]]
slot=${paths[0]}
[[ "$slot" != *'/../'* ]]
# Replace _only_ the dummy slot of our debug test package while it is stopped.
# No adb push to /sdcard, no launch into backup, no reuse of user worlds.
adb shell "run-as $pkg sh -c 'test ! -e ${slot}_backup'"
adb shell -T "run-as $pkg sh -c 'cat > $slot'" < "$out/save/eon_world"
original=$(sha256sum "$out/save/eon_world" | cut -d' ' -f1)
state_sha() {
    adb exec-out run-as "$pkg" cat "$slot" | sha256sum | cut -d' ' -f1
}
[[ "$(state_sha)" == "$original" ]]
season=$(sed -nE 's/.*EON FAMILY FIXTURE OK year=678 season=([1-4]).*/\1/p' "$out/fixture.log")
[[ "$season" =~ ^[1-4]$ ]]
person=lineage.civilization_1.1
start() {
    log_start "$1"
    adb shell am start -W -n "$activity"
    wait_log "EON ANDROID START year=678 loaded=true" 150
    wait_log "EON ANDROID LAYOUT 1200x540" 45
    # Viewport appears before the cold pixel globe is ready on SwiftShader.
    wait_log "EON PIXEL MAP BAKED seed=87867631 year=678" 150
    wait_focus
}
snap() {
    local f=$1
    for _ in {1..14}; do
        adb exec-out screencap -p > "$f"
        if python3 - "$f" <<'PY'
import struct
import sys
a=open(sys.argv[1],"rb").read(24)
assert a[:8]==b"\x89PNG\r\n\x1a\n" and struct.unpack(">2I",a[16:24])==(2400,1080)
PY
        then return 0; fi
        sleep 1
    done
    return 1
}
tap_to() {
    local x=$1 y=$2 marker=$3
    for _ in 1 2 3; do
        wait_focus; adb shell input tap "$x" "$y"
        for _ in {1..10}; do
            if grep -Fq "$marker" "$out/$phase.raw"; then return 0; fi
            sleep 1
        done
    done
    echo "Touch did not reach expected control ($phase @ $x,$y): $marker"
    return 1
}
walk() {
    # The Android header uses a 48-unit inset and narrower tabs; physical 20:9 centers.
    tap_to 1626 56 "EON ANDROID VIEW history"
    tap_to 1500 156 "EON FIGURES PAGE year=678 season=$season person=$person "
    wait_log "EON FIGURE LIKENESS id=$person family=lineage.civilization_1 v=1 key=1931601191"
    sleep 1
    snap "$report/$phase-family-before.png"
    tap_to 1757 578 "EON FIGURE EPOCH GALLERY figure_epoch_gallery_open person=$person key=1931601191 dates=128:82,147:100"
    sleep 1
    snap "$report/$phase-gallery.png"
    tap_to 1200 968 "EON FIGURE EPOCH GALLERY figure_epoch_gallery_back person=$person key=1931601191 dates="
    sleep 1
    snap "$report/$phase-family-back.png"
    # Compare screenshot pixels, not possible volatile PNG metadata. No moving
    # map should be on this subpage; exact equality proves actual return.
    compare -metric AE "$report/$phase-family-before.png" "$report/$phase-family-back.png" null: 2> "$out/$phase.diff"
    [[ "$(cat "$out/$phase.diff")" == 0 ]]
    ! grep -Eq 'EON SAVE BLOCKED|ERROR:(SCRIPT|GUI|RESOURCE|GAMESYS|CRASH)' "$out/$phase.raw"
    [[ "$(state_sha)" == "$original" ]]
}
start first
walk
adb shell am force-stop "$pkg"
[[ "$(state_sha)" == "$original" ]]
start reload
walk
printf '%s\n' 'API 35/x86_64 emulator (not Poco): two real app launches, ordinary Chronicle→Families→Reiam gallery→return; no time/save mutation.' > "$report/result.txt"
