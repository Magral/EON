#!/usr/bin/env python3
"""Positive EON turn/family smoke, through visible game controls on API 35."""
import argparse
import io
from dataclasses import dataclass
from pathlib import Path
import re
import struct
import subprocess
import time

PACKAGE = "com.magral.eon.turnfamily.smoke"
LINE = re.compile(r"^\S+\s+\S+\s+(\d+)\s+\d+\s+D\s+defold\s+:\s+DEBUG:SCRIPT: (.*)$")
PREFIX = "EON TURN PROBE "
HOME_LINE = "lineage.civilization_1."
ANCESTOR = HOME_LINE + "1"
CHILD = HOME_LINE + "2"

@dataclass(frozen=True)
class Frame:
    serial: int
    seed: int
    year: int
    season: int
    view: str
    event: int
    region: int
    modal: int
    selected: str
    stamp: str
    width: int
    height: int
    actions: dict

    @classmethod
    def parse(cls, line):
        serial, seed, year, season, view, event, region, modal, selected, stamp, w, h, *rest = (
            line.removeprefix(PREFIX + "FRAME ").split()
        )
        opts = {}
        for button in (rest[0].split(",") if rest else ()):
            label, x, y = button.split(":")
            assert label not in opts
            opts[label] = int(x), int(y)
        return cls(int(serial), int(seed), int(year), int(season), view, int(event), int(region),
                   int(modal), selected, stamp, int(w), int(h), opts)

def screen_tap(frame, label, screenshot):
    """Defold screen coordinates start at bottom-left, Android taps at top-left."""
    if (frame.width, frame.height) != screenshot:
        raise AssertionError(f"Game viewport {frame.width}x{frame.height} vs screenshot {screenshot}")
    w, h = screenshot
    x, y_bottom = frame.actions[label]
    top = h - y_bottom
    if not (0 < x < w and 0 < top < h):
        raise AssertionError(f"Tap outside verified fullscreen game viewport: {x},{top}")
    return x, top

def png_size(blob):
    if blob[:8] != b"\x89PNG\r\n\x1a\n" or blob[12:16] != b"IHDR":
        raise RuntimeError("adb screencap did not return a PNG")
    return struct.unpack(">II", blob[16:24])

def adb(*args, timeout=14, binary=False):
    return subprocess.check_output(["adb", *args], timeout=timeout, text=not binary)

class Log:
    def __init__(self, path):
        self.path = path
        self.rows = []
        self.pending = b""
        self.offset = 0

    def refresh(self):
        with self.path.open("rb") as f:
            f.seek(self.offset)
            new = f.read()
        self.offset += len(new)
        data = (self.pending + new).split(b"\n")
        self.pending = data.pop()
        for row in data:
            t = row.decode("utf-8", "replace").rstrip("\r")
            m = LINE.match(t)
            if m:
                self.rows.append((int(m[1]), m[2]))

    def count(self):
        self.refresh()
        return len(self.rows)

    def fresh(self, pid, after):
        self.refresh()
        return (body for owner, body in self.rows[after:] if owner == pid)

def self_test():
    sample = Frame.parse(PREFIX+"FRAME 7 87867631 134 1 history 74 95 0 " +
                         CHILD+" abcd 2400 1080 figure_tree_previous:1200:118")
    assert screen_tap(sample, "figure_tree_previous", (2400, 1080)) == (1200, 962)
    assert sample.selected == CHILD and sample.season == 1
    try:
        screen_tap(sample, "figure_tree_previous", (1080, 2400))
    except AssertionError:
        pass
    else:
        raise AssertionError("Wrong screenshot axes accepted")
    p1 = "12-20 15:43:15.169  2601  2624 D defold  : DEBUG:SCRIPT: "+PREFIX+"HIT 8 figure_tree_node_2 1200 118"
    p2 = "12-20 15:43:15.169  2660  2674 W defold  : DEBUG:SCRIPT: "+PREFIX+"HIT 8 figure_tree_node_2 1200 118"
    assert LINE.fullmatch(p1)[1] == "2601" and LINE.fullmatch(p2) is None
    # A previous process may have emitted a perfectly matching event; partial
    # logcat writes may span polls. Neither can acknowledge a fresh tap.
    class BufferedFixture:
        raw = (p1 + "\n").encode()
        def open(self, mode):
            assert mode == "rb"
            return io.BytesIO(self.raw)
    fixture = BufferedFixture()
    stream = Log(fixture)
    cut = stream.count()
    assert cut == 1 and not list(stream.fresh(2601, cut))
    fixture.raw += (p1 + "\n" + p1.replace("2601", "3175")).encode()
    assert not list(stream.fresh(3175, cut))
    fixture.raw += b"\n"
    assert len(list(stream.fresh(3175, cut))) == 1
    assert len(list(stream.fresh(2601, cut))) == 1
    launcher = "mCurrentFocus=Window{f41 u0 Application Not Responding: "
    assert launcher_anr_package(launcher+"Quickstep}") == "com.android.launcher3"
    assert launcher_anr_package(launcher+"com.android.launcher3}") == "com.android.launcher3"
    assert launcher_anr_package(launcher+"com.google.android.apps.nexuslauncher}") == "com.google.android.apps.nexuslauncher"
    assert launcher_anr_package(launcher+PACKAGE+"}") is None
    assert launcher_anr_package(launcher+"Quickstep.fake}") is None
    assert launcher_anr_package("mCurrentFocus=Window{f41 u0 com.android.launcher3/.Launcher}") is None
    # Exercise the focus gate itself: only the whitelisted launcher is
    # stopped, retry is bounded, and the expected EON PID is never redrawn
    # or replaced to fake recovery.
    from unittest.mock import patch
    class FocusArtifact:
        def __truediv__(self, _): return self
        def write_text(self, *_args, **_kw): pass
    app=Game("activity", FocusArtifact())
    app.pid=2325
    def bounded(read, seconds, message):
        assert seconds==18
        for _ in range(2):
            if read():
                return True
        raise TimeoutError(message)
    mine=f"mCurrentFocus=Window{{abc u0 {PACKAGE}/.Activity}}"
    app.until=bounded
    app.process=lambda:2325
    with patch.object(app,"focus_window",side_effect=[launcher+"Quickstep}",mine]), \
            patch(f"{__name__}.adb") as commands:
        app.require_focus()
        assert list(commands.call_args[0])==["shell","am","force-stop","com.android.launcher3"]
        assert commands.call_count==1
    with patch.object(app,"focus_window",return_value=launcher+PACKAGE+"}"), \
            patch(f"{__name__}.adb") as commands:
        try:
            app.require_focus()
        except TimeoutError:
            pass
        else:
            raise AssertionError("EON ANR must not count as focused")
        commands.assert_not_called()
    print("Probe parser, fresh PID gate, viewport inversion and launcher ANR allowlist self-test passed.")

def launcher_anr_package(focused):
    # This is the same narrow allowlist as the legacy API35 smoke. Match the
    # dialog's title, not a component name anywhere in the window dump.
    title = re.search(
        r"\bApplication Not Responding:\s+"
        r"(Quickstep|com[.]android[.]launcher3|com[.]google[.]android[.]apps[.]nexuslauncher)"
        r"(?=\}|\s|$)", focused)
    if not title:
        return None
    shell = title[1]
    return "com.android.launcher3" if shell=="Quickstep" else shell

class Game:
    def __init__(self, activity, report):
        self.activity, self.report = activity, report
        self.log = Log(report/"runtime.log")
        self.deadline = time.monotonic() + 900
        self.pid = None
        self.size = None

    def until(self, read, seconds, message):
        end = min(self.deadline, time.monotonic()+seconds)
        while time.monotonic() < end:
            r = read()
            if r:
                return r
            time.sleep(.25)
        raise TimeoutError(message)

    def process(self):
        result = subprocess.run(["adb","shell","pidof",PACKAGE], check=False,
                                capture_output=True, timeout=14, text=True)
        s = result.stdout.strip()
        return int(s) if re.fullmatch(r"\d+", s) else None

    def focus_window(self):
        snapshot = adb("shell","dumpsys","window","displays")
        return next((s.strip() for s in snapshot.splitlines() if "mCurrentFocus=" in s),"<missing>")

    def focus(self):
        return f"{PACKAGE}/" in self.focus_window()

    def require_focus(self):
        recovered = False

        def ready():
            nonlocal recovered
            assert self.process() == self.pid, "process changed while waiting for focus"
            focused = self.focus_window()
            (self.report/"focus.txt").write_text(focused+"\n",encoding="utf-8")
            if f"{PACKAGE}/" in focused:
                return True
            launcher = launcher_anr_package(focused)
            if launcher and not recovered:
                recovered = True
                # A known emulator launcher alert can steal a healthy EON
                # window. Never dismiss an EON/unknown ANR or retry the app.
                print(f"PID {self.pid}: recovering emulator launcher ANR {launcher}: {focused}",flush=True)
                adb("shell","am","force-stop",launcher)
            return False

        self.until(ready, 18, "focus did not return to EON; see focus.txt")
        assert self.process() == self.pid, "process changed unexpectedly"

    def marker(self, after, rx, seconds=100):
        return self.until(lambda: next((s for s in self.log.fresh(self.pid, after)
                                       if re.fullmatch(rx,s)),None), seconds,
                          f"PID {self.pid}: no fresh {rx}")

    def frame(self, label=None, after=0, **state):
        def read():
            latest = next((Frame.parse(row) for row in reversed(list(self.log.fresh(self.pid, after)))
                           if row.startswith(PREFIX+"FRAME ")),None)
            if latest and (not label or label in latest.actions) and all(
                    getattr(latest,k)==v for k,v in state.items()):
                assert latest.seed == 87867631
                return latest
        return self.until(read, 40, f"PID {self.pid}: expected displayed {label}, {state}")

    def start(self, year, restored):
        before = self.log.count()
        old = self.pid
        adb("shell","am","start","-W","-n",self.activity,timeout=45)
        def new_proc():
            p = self.process()
            return p if p != old else None
        self.pid = self.until(new_proc, 30, "launch didn't produce a new process")
        self.marker(before, rf"EON ANDROID START year={year} loaded={str(restored).lower()}", 90)
        self.require_focus()
        raw = adb("exec-out","screencap","-p",binary=True)
        self.size = png_size(raw)
        assert self.size[0]*9 == self.size[1]*20, f"not the tested 20:9 layout: {self.size}"
        f = self.frame("turn_go", before, year=year, season=1, view="map", modal=0)
        assert (f.width,f.height)==self.size
        return before

    def tap(self, label, **state):
        self.require_focus()
        for attempt in range(2):
            f = self.frame(label, **state)
            x, top = screen_tap(f,label,self.size)
            after = self.log.count()
            # Catch any actually dispatched button, not just the requested name.
            print(f"PID {self.pid} tap {label} at {x},{top} (attempt {attempt+1})",flush=True)
            adb("shell","input","tap",str(x),str(top))
            try:
                hit = self.marker(after, PREFIX+r"HIT \d+ \S+ -?\d+\.\d+ -?\d+\.\d+",12)
            except TimeoutError:
                if attempt:
                    raise
                # One reattempt only if the app still displays that same
                # state and no dispatched touch was logged in the interval.
                self.require_focus()
                if self.frame(label, **state) != f:
                    raise AssertionError("button state changed without a confirmed dispatch")
                for row in self.log.fresh(self.pid,after):
                    if row.startswith(PREFIX+"HIT "):
                        raise AssertionError("late dispatch: do not tap again")
                continue
            _, action, sx, sy = hit.removeprefix(PREFIX+"HIT ").split()
            if not (action==label and abs(x-float(sx))<=10 and abs(f.height-top-float(sy))<=10):
                raise AssertionError(f"Wrong viewport or intercepted touch: wanted {label} got {hit}")
            return after
        raise AssertionError("no physical input delivered")

    def snapshot(self,name):
        self.require_focus()
        b = adb("exec-out","screencap","-p",binary=True)
        assert png_size(b)==self.size
        (self.report/f"{name}.png").write_bytes(b)

    def turn_choice(self,n,year,start_year):
        c = self.tap("turn_go",year=start_year,modal=0)
        self.marker(c,rf"EON TURN UI START phase=seeking year={start_year} season=1 steps=\d+",30)
        self.marker(c,rf"EON TURN UI CHOICE id={n} year={year} season=1 total=\d+",120)
        action = f"creator_choice_{n}_observe"
        d = self.tap(action,year=year,modal=1)
        self.marker(d,rf"EON CREATOR RULE CHOICE id={n} action=observe year={year} saved=true",30)
        self.frame("turn_go",d,year=year,modal=0)

    def tree(self):
        a = self.tap("view_history",view="map",year=134,modal=0)
        self.frame("figure_open",a,view="history",year=134,season=1)
        a = self.tap("figure_open",view="history",year=134)
        self.marker(a,rf"EON FIGURES PAGE year=134 season=1 person={re.escape(ANCESTOR)} parent=nil .*")
        self.frame("figure_tree_open",a,view="history",year=134)
        a = self.tap("figure_tree_open",view="history",year=134)
        f = self.frame("figure_tree_node_2",a,view="history",year=134,season=1,selected=ANCESTOR)
        assert re.fullmatch(r"[a-f0-9]+", f.stamp)
        return f.stamp

    def select_child(self):
        a = self.tap("figure_tree_node_2",view="history",year=134,selected=ANCESTOR)
        self.marker(a,rf"EON TREE figure_tree_node_2 from={re.escape(ANCESTOR)}"
                      rf" to={re.escape(CHILD)} parent={re.escape(ANCESTOR)} at=134:1",30)
        return self.frame("figure_tree_previous",a,view="history",year=134,season=1,selected=CHILD).stamp

    def run(self):
        self.start(0,False)
        previous=0
        for seq,year in enumerate((6,22,38,54,70,86,102),1):
            self.turn_choice(seq,year,previous)
            previous=year
        a=self.tap("turn_go",year=102,modal=0)
        self.marker(a,r"EON TURN UI CHAPTER id=74 region=95 year=116 season=1 total=\d+",120)
        self.frame("history_site",a,view="history",year=116,event=74)
        self.snapshot("founding-116")
        a=self.tap("history_site",view="history",year=116,event=74)
        self.marker(a,r"EON PIXEL CHRONICLE REGION FOCUS sector=95 .*",120)
        self.frame("planet_framing",a,view="map",year=116,region=95)
        a=self.tap("planet_framing",view="map",year=116,region=95)
        self.marker(a,r"EON PIXEL APPROACH seed=87867631 year=116 sector=95 .*",30)
        self.marker(a,r"EON PIXEL GROUND lift=.*",150)
        self.marker(a,r"EON PIXEL LAND RESIDENTS seed=87867631 year=116 sector=95"
                      r" id=settlement_1 species=spore_fern .* shape=fern_mobile marks=1 vertices=[1-9]\d* .*",30)
        self.marker(a,r"EON FERN RESIDENT CARD 87867631:116:95:settlement_1:"
                      r"civilization_1:spore_fern:116 body=plant_mobile_frond",30)
        self.frame("settlement_local",a,view="map",year=116,region=95)
        self.snapshot("spore-surface-116")
        a=self.tap("settlement_local",view="map",year=116,region=95)
        self.marker(a,r"EON ANDROID SETTLEMENT LOCAL region=95 from=map",30)
        self.frame("settlement_back",a,view="settlement",year=116,region=95)
        self.snapshot("spore-settlement-116")
        a=self.tap("settlement_back",view="settlement",year=116,region=95)
        self.frame("history_return",a,view="map",year=116,region=95)
        a=self.tap("history_return",view="map",year=116,region=95)
        self.marker(a,r"EON CHRONICLE REGION RETURN event=74 region=95 year=116 season=1",30)
        self.frame("turn_go",a,view="history",year=116,event=74)
        self.turn_choice(8,118,116)
        self.turn_choice(9,134,118)
        stamp=self.tree()
        assert self.select_child()==stamp, "reading changed the saved world"
        self.snapshot("spore-tree-134")

        # Background first; launcher focus and then the original app/PID are required.
        start=self.log.count()
        original=self.pid
        adb("shell","input","keyevent","KEYCODE_HOME")
        self.until(lambda: not self.focus(),18,"HOME never removed game focus")
        assert self.process()==original,"HOME killed the running game"
        adb("shell","am","start","-W","-n",self.activity,timeout=45)
        self.require_focus()
        a=self.tap("figure_tree_previous",view="history",year=134,selected=CHILD)
        self.marker(a,rf"EON TREE figure_tree_previous from={re.escape(CHILD)}"
                      rf" to={re.escape(ANCESTOR)} parent=- at=134:1",30)
        assert not any(e.startswith("EON ANDROID START ") for e in self.log.fresh(original,start))
        assert self.select_child()==stamp, "foreground restoration changed game state"
        self.snapshot("spore-tree-after-home")

        # Cold restore. The tree is reopened from the ordinary Chronicle screen.
        adb("shell","am","force-stop",PACKAGE)
        self.until(lambda: self.process() is None, 18, "old EON process survived force-stop")
        self.start(134,True)
        after=self.tree()
        assert after==stamp and self.select_child()==stamp,"saved ancestor/child state changed after process restart"
        self.snapshot("spore-tree-after-restart")
        print(f"EON normal-turn family proof passed: {original} -> {self.pid}, year=134:1 stamp={stamp}",flush=True)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test",action="store_true")
    parser.add_argument("apk",nargs="?",type=Path)
    parser.add_argument("out",nargs="?",type=Path)
    args=parser.parse_args()
    self_test()
    if args.self_test:
        return
    if not args.apk or not args.out:
        parser.error("apk/out needed")
    args.out.mkdir(parents=True,exist_ok=True)
    adb("shell","settings","put","global","hide_error_dialogs","1")
    adb("shell","settings","put","secure","anr_show_background","0")
    adb("shell","settings","put","secure","immersive_mode_confirmations","confirmed")
    adb("shell","wm","size","1080x2400")
    adb("shell","wm","density","160")
    adb("install",str(args.apk),timeout=90)
    entry=adb("shell","cmd","package","resolve-activity","--brief",PACKAGE).strip().splitlines()[-1]
    if not entry.startswith(PACKAGE+"/"):
        raise RuntimeError(f"unexpected test activity: {entry}")
    # Wait out the emulator's initial light/dark theme recreation before the
    # ordinary fresh launch, rather than silently accepting a different PID.
    time.sleep(8)
    adb("logcat","-c")
    with (args.out/"runtime.log").open("wb") as file:
        p = subprocess.Popen(["adb","logcat","-v","threadtime","-s",
                              "defold:D","AndroidRuntime:E","libc:F","DEBUG:F"],stdout=file)
        try:
            Game(entry,args.out).run()
            transcript=(args.out/"runtime.log").read_text(encoding="utf-8",errors="replace")
            assert not re.search(r"ERROR:(SCRIPT|GUI|RESOURCE|RENDER|CRASH)|EON SAVE BLOCKED|EON TURN UI SAVE ERROR",transcript)
        except Exception:
            try:
                (args.out/"failure.png").write_bytes(adb("exec-out","screencap","-p",binary=True))
            except (OSError,subprocess.SubprocessError) as err:
                print(f"Failure screenshot unavailable: {err}",flush=True)
            for name, argv in (
                ("failure-windows.txt", ("shell","dumpsys","window","displays")),
                ("failure-activity.txt", ("shell","dumpsys","activity","activities")),
                ("failure-pid.txt", ("shell","pidof",PACKAGE)),
            ):
                try:
                    (args.out/name).write_text(adb(*argv),encoding="utf-8")
                except (OSError,subprocess.SubprocessError) as err:
                    print(f"{name} unavailable: {err}",flush=True)
            raise
        finally:
            p.terminate()
            p.wait(timeout=6)

if __name__=="__main__":
    main()
