#!/usr/bin/env bash
set -euo pipefail

executable=$(realpath "$1")
reports=$(realpath -m "$2")
mkdir -p "$reports"
save_dir=$(mktemp -d)
trap 'rm -rf "$save_dir"' EXIT
export DM_SAVE_HOME="$save_dir"
export LIBGL_ALWAYS_SOFTWARE=1

run() {
    local start=$1 loaded=$2 finish=$3
    local log="$reports/defold-smoke-$finish.log"
    (cd "$(dirname "$executable")" && timeout 60s xvfb-run -a "$executable" \
        "--config=eon.smoke_year=$finish" "--config=eon.world_slots_smoke=1") 2>&1 | tee "$log"
    grep -F "EON OBSERVATORY READY" "$log"
    grep -F "EON SMOKE START year=$start loaded=$loaded" "$log"
    grep -F "EON SMOKE SAVED year=$finish" "$log"
    grep -F "EON WORLDS SMOKE PASSED alternate=" "$log"
    for view in map chart tree civilization technology science history creator outcome; do
        grep -Fx "DEBUG:SCRIPT: EON SMOKE VIEW $view" "$log"
    done
    if grep -Eq 'ERROR:(SCRIPT|GUI)|EON (.*SAVE ERROR|SAVE BLOCKED)' "$log"; then
        return 1
    fi
}

run 0 false 10
run 10 true 20

first=$(sed -n 's/.*EON WORLDS SMOKE PASSED alternate=//p' "$reports/defold-smoke-10.log")
second=$(sed -n 's/.*EON WORLDS SMOKE PASSED alternate=//p' "$reports/defold-smoke-20.log")
[[ -n "$first" && "$first" == "$second" ]]
