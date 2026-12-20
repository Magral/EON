"""Read one completed, PID-bound map render; never infer focus from a raw route."""

import math
import re
import sys

GAME = re.compile(r"^\d\d-\d\d\s+\S+\s+(\d+)\s+\d+\s+D\s+defold\s*:\s+DEBUG:SCRIPT: (.*)$")
PAINT = re.compile(r"EON PIXEL MIGRATION PAINT seed=87867631 year=(\d+) focus=(\d+) routes=(\S*)")
CONTROLS = "EON ANDROID PLANET CONTROLS rebuilt layer=migration "


def verified_paint(lines, pid, layer_after, paint_after, focus):
    active = controls = False
    latest = None
    for line_no, line in enumerate(lines, 1):
        m = GAME.fullmatch(line.rstrip())
        if line_no <= layer_after or not m or int(m[1]) != pid:
            continue
        msg = m[2]
        if msg.startswith("EON ANDROID VIEW ") and msg != "EON ANDROID VIEW map":
            return None
        if msg.startswith("EON ANDROID LAYER "):
            if active or msg != "EON ANDROID LAYER migration":
                return None  # Another controller/layer must not arm this tap.
            active = True
        if not active:
            continue
        if msg.startswith(("EON PIXEL LIVE ROUTE ", "EON PIXEL UNUSED RIGHT ")):
            return None
        if msg.startswith(CONTROLS):
            controls = True
        if line_no > paint_after and msg.startswith("EON PIXEL MIGRATION PAINT "):
            latest = PAINT.fullmatch(msg)
    if not (active and controls and latest and int(latest[2]) == focus):
        return None

    routes = []
    for row in latest[3].split(","):
        a = row.split(":")
        if len(a) != 3 or not all(n.isdecimal() for n in a[:2]):
            return None
        try:
            src, dst, amount = int(a[0]), int(a[1]), float(a[2])
        except ValueError:
            return None
        if not (1 <= src <= 128 and 1 <= dst <= 128 and src != dst and math.isfinite(amount) and amount > 0):
            return None
        routes.append((src, dst))
    # A real recorded >0 corridor is present in both tested views. The whole
    # globe must additionally have a route the local filter actually removed.
    if len(set(routes)) != len(routes) or (60, 59) not in routes:
        return None
    if focus and any(focus not in route for route in routes):
        return None
    if not focus and not any(59 not in route for route in routes):
        return None
    return int(latest[1])


if __name__ == "__main__":
    path, pid, layer_after, paint_after, focus = sys.argv[1:]
    with open(path, encoding="utf-8", errors="replace") as log:
        year = verified_paint(log, int(pid), int(layer_after), int(paint_after), int(focus))
    if year is None:
        sys.exit(1)
    print(year)
