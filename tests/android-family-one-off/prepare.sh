#!/usr/bin/env bash
# Build-only, on an ephemeral GitHub runner. Exact production sources are untouched.
set -euo pipefail
src=$(realpath "$1")
out=$(realpath -m "$2")
expect=6f6eff189ae862d71c3dd27d517096f54e79e3b6
[[ ${GITHUB_ACTIONS:-} == true && ${RUNNER_OS:-} == Linux && "$(git -C "$src" rev-parse HEAD)" == "$expect" ]]
[[ "$out/" == "${RUNNER_TEMP:?}/"* ]]
mkdir -p "$out/home/data" "$out/save" "$out/fixture-src"
bob="$out/bob.jar"
curl -fsSL --retry 3 -o "$bob" https://github.com/defold/defold/releases/download/1.14.1/bob.jar
git -C "$src" archive HEAD | tar -xf - -C "$out/fixture-src"
temp="$out/fixture-src"
cat > "$temp/archive_fixture.collection" <<'EOT'
name: "archive_fixture"
instances { id: "p" prototype: "/archive_fixture.go" position { x: 0 y: 0 z: 0 } rotation { x: 0 y: 0 z: 0 w: 1 } }
EOT
cat > "$temp/archive_fixture.go" <<'EOT'
components { id: "test" component: "/archive_fixture.script" position { x: 0 y: 0 z: 0 } rotation { x: 0 y: 0 z: 0 w: 1 } }
EOT
cat > "$temp/archive_fixture.script" <<'EOT'
-- Only this transient Linux fixture generator requires the test; APK is built
-- from the clean checkout and won't contain a hard-coded replay or save.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Reader=require "scripts.figures_reader"
local Epoch=require "scripts.figure_epoch_style"
local function proof()
    local w=require("tests.figure_evidence_retention_worlds").plant()
    assert(w.meta.seed==87867631 and w.meta.year==678 and w.chronicle.sequence==485)
    local restored=assert(Slots.load(1))
    assert(E.Save.boundary_stamp(restored)==E.Save.boundary_stamp(w))
    local v=assert(Reader.select(restored,1,1))
    local rows=Epoch.history(restored,v.line,v.person)
    assert(v.person.name=="Реиам" and v.person.id=="lineage.civilization_1.1" and v.person.portrait.k==1931601191)
    assert(#rows==2 and rows[1].year==128 and rows[1].event_id==82 and rows[2].year==147 and rows[2].event_id==100)
    for _,e in ipairs(restored.chronicle.entries) do assert(e.id~=82 and e.id~=100) end
    print(("EON FAMILY FIXTURE OK year=%d season=%d seq=%d person=%s key=%d dates=%d:%d,%d:%d"):format(
        restored.meta.year,restored.planet.climate.season_index,restored.chronicle.sequence,v.person.id,
        v.person.portrait.k,rows[1].year,rows[1].event_id,rows[2].year,rows[2].event_id))
end
function init()
    local ok,err=xpcall(proof,debug.traceback)
    if not ok then print("EON FAMILY FIXTURE FAILED "..tostring(err)) end
    msg.post("@system:","exit",{code=ok and 0 or 1})
end
EOT
cat > "$out/fixture.settings" <<'EOT'
[bootstrap]
main_collection = /archive_fixture.collectionc
[display]
width = 320
height = 240
EOT
cat > "$out/android.settings" <<'EOT'
[android]
package = com.magral.eon.archiveproof
[eon]
android_probe = 1
turn_probe = 1
pixel_globe = 1
EOT
(cd "$temp"; java -jar "$bob" --platform x86_64-linux --variant debug --settings "$out/fixture.settings" --archive \
    --bundle-output "$out/fixture-bin" resolve build bundle)
(cd "$out/fixture-bin/EON"; export HOME="$out/home" XDG_DATA_HOME="$out/home/data" DM_SAVE_HOME="$out/save"
    export LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=2 ALSOFT_DRIVERS=null
    timeout 240s xvfb-run -a ./EON.x86_64 --graphics-adapter=opengl) > "$out/fixture.log" 2>&1 || { tail -n 40 "$out/fixture.log"; exit 1; }
grep -Eq 'EON FAMILY FIXTURE OK year=678 season=[1-4] seq=485 person=lineage\.civilization_1\.1 key=1931601191 dates=128:82,147:100' "$out/fixture.log"
! grep -Fq 'EON FAMILY FIXTURE FAILED' "$out/fixture.log"
[[ -s "$out/save/eon_world" ]]
(cd "$src"; java -jar "$bob" --platform arm64-android --architectures x86_64-android \
    --variant debug --settings "$out/android.settings" --archive --bundle-format apk \
    --bundle-output "$out/actual-bin" resolve build bundle)
