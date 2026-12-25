#!/usr/bin/env bash
# Optional real Defold save round-trip. No EON save paths or public build.
# Usage: JAVA=/path/to/java tests/run_kalduzh_native_slot.sh /abs/path/bob.jar
# Requires a working DISPLAY (or invoke with xvfb-run).
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
bob="${1:?pass the absolute path to Defold 1.14.1 bob.jar}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
mkdir -p input tests saves
cp -R "$repo/scripts" .
cp "$repo/tests/"homeworld_{access,screen,scenario,timeline}.lua tests/
cp "$repo/tests/kalduzh_native_slot.script.in" probe.script
: >input/game.input_binding
cat >game.project <<'EOF'
[project]
title = K2 Native Save Test
[bootstrap]
main_collection = /probe.collectionc
[display]
width = 320
height = 240
EOF
cat >probe.collection <<'EOF'
name: "probe"
instances {
 id: "p"
 prototype: "/probe.go"
 position { x: 0.0 y: 0.0 z: 0.0 }
 rotation { x: 0.0 y: 0.0 z: 0.0 w: 1.0 }
}
EOF
cat >probe.go <<'EOF'
components {
 id: "test"
 component: "/probe.script"
 position { x: 0.0 y: 0.0 z: 0.0 }
 rotation { x: 0.0 y: 0.0 z: 0.0 w: 1.0 }
}
EOF
"${JAVA:-java}" -jar "$bob" --platform x86_64-linux --variant debug --bundle-output "$work/bundle" --archive build bundle
exe="$(find "$work/bundle" -name '*.x86_64' -type f -print -quit)"
export EON_NATIVE_SLOT_PROBE="$work/saves"
export HOME="$work/home" XDG_DATA_HOME="$work/home/.local/share" XDG_CACHE_HOME="$work/cache"
mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME"
timeout 35s "$exe" 2>&1 | tee "$work/probe.log"
grep -Fq 'EON K2 NATIVE SLOT PASS' "$work/probe.log"
