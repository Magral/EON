#!/usr/bin/env python3
"""Stage passive debug probes only in a clean, disposable CI source directory."""
import argparse
from pathlib import Path

HERE = Path(__file__).resolve().parent
RENDER = "\nfunction init(self)\n"
HIT = "            if gui.pick_node(button.node, action.x, action.y) then\n"

def stage(src, helper):
    assert src.count(RENDER) == 1, "render wrapper anchor moved"
    assert src.count(HIT) == 1, "touch probe anchor moved"
    # The only two inserted calls: report an actual rendered node and the actual
    # hit selected by Defold. The ordinary input dispatcher is unchanged.
    # Keep probe-only locals in their own Lua closure: the production chunk
    # already approaches LuaJIT's hard 200-register-local limit.
    scope = "\ndo (function()\n" + helper + "\nend)() end\n"
    return src.replace(RENDER, scope + RENDER).replace(
        HIT, HIT + "                self:eon_turn_proof_hit(button.action,action)\n")

GROUND_REQUEST = "local function request(self,cam,trace)\n"
GROUND_REUSE = "  return\n end\n serial=serial+1\n"
GROUND_POST = ' msg.post("@render:","eon_pixel_map_bake",{serial=serial,'
GROUND_OBSERVE = r'''local ground_probe_kind,ground_probe_key,ground_probe_at
local function ground_proof(kind,serial,cam,w,s,paused)
 local t=socket.gettime()
 local key=("%d:%d:%d"):format(s.cx,s.cz,kind=="REUSE" and serial or 0)
 if kind==ground_probe_kind and key==ground_probe_key
    and (kind=="POST" or t-ground_probe_at<.5) then return end
 ground_probe_kind,ground_probe_key,ground_probe_at=kind,key,t
 print(("EON GROUND PROBE %s serial=%d seed=%d year=%d paused=%s cx=%d cz=%d"):format(
   kind,serial,w.meta.seed,w.meta.year,tostring(paused==true),s.cx,s.cz))
end

'''

def stage_ground(src):
    # Instrument the actual early return and post, not the trace-only bake marker.
    for anchor in (GROUND_REQUEST, GROUND_REUSE, GROUND_POST):
        assert src.count(anchor) == 1, f"ground observer anchor moved: {anchor}"
    return (src.replace(GROUND_REQUEST, GROUND_OBSERVE + GROUND_REQUEST)
            .replace(GROUND_REUSE,
                     '  ground_proof("REUSE",serial,cam,w,stream,self.paused)\n' + GROUND_REUSE)
            .replace(GROUND_POST,
                     ' if full then ground_proof("POST",serial,cam,w,stream,self.paused) end\n' + GROUND_POST))


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("staged_repo", type=Path)
    opt = args.parse_args()
    target = opt.staged_repo.resolve()
    # Do not allow this command to instrument the live checkout or another repo.
    assert target.name == "eon-turn-family-ci-source" and not (target / ".git").exists()
    entry = target / "main/eon.gui_script"
    helper = (HERE / "android_turn_family_observe.lua").read_text(encoding="utf-8")
    source = entry.read_text(encoding="utf-8")
    result = stage(source, helper)
    entry.write_text(result, encoding="utf-8")
    pixel = target / "pixel/scene.lua"
    pixel.write_text(stage_ground(pixel.read_text(encoding="utf-8")),encoding="utf-8")
    print("Passive Android proof controls staged; no input is injected into the game.")

if __name__ == "__main__":
    main()
