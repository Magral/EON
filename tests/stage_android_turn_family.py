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
    return src.replace(RENDER, "\n" + helper + "\n" + RENDER).replace(
        HIT, HIT + "                eon_turn_proof_hit(self,button.action,action)\n")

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
    print("Passive Android proof controls staged; no input is injected into the game.")

if __name__ == "__main__":
    main()
