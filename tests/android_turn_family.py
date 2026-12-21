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
import zlib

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
    test_size=(40,40)
    px=bytes((17,23,41,255))*(40*40)
    hd=struct.pack("<4I",40,40,1,0)
    full,crop=raw_ground(hd+px,test_size)
    assert full==px and png_size(ground_png(full,test_size))==test_size
    assert raw_ground(hd[:12]+px,test_size)==(full,crop)
    assert ground_change(crop,crop)==0
    assert ground_change(crop,bytes((255,23,41,0))*(len(crop)//4),12)==1
    assert ground_change(crop,bytes((17,23,41,0))*(len(crop)//4),12)==0
    warm_pattern=GROUND.pattern.replace("(REUSE|POST)","REUSE").replace(r"(-?\d+) cz=(-?\d+)","0 cz=0")
    assert re.fullmatch(warm_pattern,"EON GROUND PROBE REUSE serial=321 seed=87867631 year=116 paused=true cx=0 cz=0")
    assert not re.fullmatch(warm_pattern,"EON GROUND PROBE POST serial=321 seed=87867631 year=116 paused=true cx=0 cz=0")
    inner = [f"EON PATCH CHUNK key={x}:{z}" for x,z in GROUND_START_CHUNKS
             if max(abs(x),abs(z))<=1]
    outer = [f"EON PATCH CHUNK key={x}:{z}" for x,z in sorted(GROUND_START_CHUNKS)
             if max(abs(x),abs(z))==2]
    assert len(ground_missing_chunks(inner))==16
    assert len(ground_missing_chunks(inner+outer[:-1]+[inner[0]]))==1
    assert not ground_missing_chunks(inner+outer)
    # Intra-window POST is real movement but does not acknowledge the target.
    assert first_ground_window(["EON GROUND PROBE POST serial=126 seed=87867631 year=116 paused=true cx=0 cz=0"]) is None
    target_window = "EON PATCH WINDOW cx=1 cz=0"
    assert first_ground_window(["EON PATCH WINDOW cx=-1 cz=0",target_window]) != target_window
    app.size = (2400,1080)
    app.focus = lambda: True
    app.process = lambda: app.pid
    # The target may arrive only on a second real swipe. Once confirmed the
    # driver must neither send another swipe nor accept a previous PID.
    for expected in (2,4):
        rows = []
        class SwipeLog:
            def fresh(self, owner, after):
                assert owner == app.pid and after == 1
                return iter(rows)
        app.log = SwipeLog()
        def bounded_pan_wait(read, seconds, message):
            if read():
                return True
            raise TimeoutError(message)
        app.until = bounded_pan_wait
        def send(*args, **_kw):
            assert args == ("shell","input","swipe","1190","590","520","590","900"),args
            rows.append("EON GROUND PROBE POST within original window")
            if expected==2 and len(rows)==2:
                rows.append(target_window)
        with patch(f"{__name__}.adb",side_effect=send) as commands:
            try:
                app.pan_until_crossed(1,("token","task"),lambda: ("token","task"))
                assert expected == 2, "one-window redraw falsely accepted"
            except TimeoutError:
                assert expected==4, "genuine target window missed"
            assert commands.call_count == expected,commands.call_count
    print("Probe, screenshot, raster, bounded swipe and launcher self-tests passed.")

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

GROUND = re.compile(r"EON GROUND PROBE (REUSE|POST) serial=(\d+) seed=87867631 "
                    r"year=116 paused=true cx=(-?\d+) cz=(-?\d+)")
ACTIVITY = re.compile(r"(?:topResumedActivity|mResumedActivity)\s*[:=]\s*"
                      r"ActivityRecord\{([0-9a-f]+) u\d+ (\S+) t(\d+)\b")

PATCH_CHUNK = re.compile(r"EON PATCH CHUNK key=(-?\d+):(-?\d+)")
# pixel/stream.lua: a fresh 0:0 window reports ready after its first 3x3,
# but can still upload the 16 known outer chunks for its 25 resident slots.
GROUND_START_CHUNKS = frozenset((x,z) for z in range(-2,3) for x in range(-2,3))

PAN_WINDOW = re.compile(r"EON PATCH WINDOW cx=-?\d+ cz=-?\d+")
PAN_TARGET = "EON PATCH WINDOW cx=1 cz=0"

def first_ground_window(events):
    return next((event for event in events if PAN_WINDOW.fullmatch(event)),None)

def ground_missing_chunks(events):
    installed = set()
    for event in events:
        m = PATCH_CHUNK.fullmatch(event)
        if m:
            installed.add((int(m[1]), int(m[2])))
    return GROUND_START_CHUNKS - installed

def raw_ground(raw, size):
    """Android 35 <w,h,format[,dataspace]> and packed RGBA/RGBX."""
    w, h, fmt = struct.unpack_from("<III", raw)
    offset = len(raw) - 4*w*h
    assert (w,h) == size and fmt in (1,2) and offset in (12,16), "unexpected raw screenshot"
    crop = b"".join(raw[offset + 4*(y*w+w*35//100):offset + 4*(y*w+w*65//100)]
                    for y in range(h*31//100,h*58//100))
    return raw[offset:],crop

def ground_png(pixels, size):
    w,h = size
    def chunk(tag, data):
        return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data))
    def row(i):
        rgb=bytearray(3*w)
        for k in range(3):
            rgb[k::3]=pixels[i+k:i+w*4:4]
        return b"\0"+rgb
    rows = b"".join(row(i) for i in range(0,len(pixels),w*4))
    return (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">2I5B",w,h,8,2,0,0,0))
            +chunk(b"IDAT",zlib.compress(rows,1))+chunk(b"IEND",b""))

def ground_change(base, other, tolerance=0):
    assert len(base) == len(other) and len(base)%4 == 0
    return sum(any(abs(base[i+k]-other[i+k]) > tolerance for k in range(3))
               for i in range(0,len(base),4)) / (len(base)//4)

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


    def pan_until_crossed(self, swipe, activity, top_activity):
        # The calibrated 670 px drag moves inside the loaded window; a full
        # neighbouring window may take several ordinary same-direction swipes.
        limit = min(self.deadline,time.monotonic()+150)
        w,h = self.size
        x1,x2,y = round(w*1190/2400),round(w*520/2400),round(h*590/1080)

        def crossed():
            window = first_ground_window(self.log.fresh(self.pid,swipe))
            if window:
                assert window==PAN_TARGET, f"unexpected first pan window: {window}"
            return window

        for attempt in range(1,5):
            if crossed():
                return
            assert self.process()==self.pid and self.focus() and top_activity()==activity, "pan lost original game"
            if crossed():
                return
            if time.monotonic() >= limit:
                break
            print(f"EON GROUND SWIPE pid={self.pid} attempt={attempt}/4 "
                  f"from={x1},{y} to={x2},{y} duration_ms=900",flush=True)
            adb("shell","input","swipe",str(x1),str(y),str(x2),str(y),"900")
            wait = min(15,max(0,limit-time.monotonic()))
            print(f"EON GROUND SWIPE WAIT pid={self.pid} attempt={attempt}/4 until_window seconds={wait:.1f}",flush=True)
            try:
                self.until(crossed,wait,"no neighbour after this swipe")
                return
            except TimeoutError:
                pass
        self.until(crossed,max(0,limit-time.monotonic()),f"PID {self.pid}: no fresh {PAN_TARGET}")

    def ground_resume(self, approach):
        # Wait for the ordinary 5x5 prefetch to finish *before* establishing a
        # stationary baseline. Only accept completed installs after this input
        # and from this PID. Do not ignore a POST during/after HOME itself.
        missing = GROUND_START_CHUNKS

        def ready():
            nonlocal missing
            events = list(self.log.fresh(self.pid,approach))
            starts = [i for i,event in enumerate(events) if event.startswith("EON PIXEL APPROACH ")]
            assert len(starts)==1, "expected exactly one surface approach from the current input and PID"
            missing = ground_missing_chunks(events[starts[0]+1:])
            return not missing

        try:
            self.until(ready,210,"initial ground prefetch did not complete")
        except TimeoutError as e:
            raise TimeoutError(f"{e}: missing {sorted(missing)}") from e
        print(f"EON GROUND PREFETCH pid={self.pid} chunks={len(GROUND_START_CHUNKS)}",flush=True)
        def probe(after, kind, seconds, cx=0, cz=0):
            return self.marker(after,
                GROUND.pattern.replace("(REUSE|POST)", kind)
                .replace(r"(-?\d+) cz=(-?\d+)", f"{cx} cz={cz}"), seconds)

        def top_activity():
            output = adb("shell","dumpsys","activity","activities")
            match = next((m for m in ACTIVITY.finditer(output)
                          if m[2].startswith(PACKAGE+"/")), None)
            assert match, "missing resumed EON ActivityRecord"
            return match[1],match[3]

        def capture(tag):
            assert self.process() == self.pid, f"{tag}: process changed"
            assert self.focus(), f"{tag}: app not focused"
            raw = adb("exec-out","screencap",binary=True)
            assert self.process() == self.pid and self.focus(), f"{tag}: lost original game"
            pixels,crop = raw_ground(raw,self.size)
            (self.report/f"ground-home-{tag}.png").write_bytes(ground_png(pixels,self.size))
            return crop

        warm = probe(self.log.count(),"REUSE",75)
        a = capture("A")
        assert len(set(zip(a[::4],a[1::4],a[2::4]))) > 16, "stationary baseline is blank"
        warm2 = probe(self.log.count(),"REUSE",15)
        assert warm==warm2, "stationary raster serial changed before HOME"
        a2 = capture("A2")
        assert ground_change(a,a2) == 0, "stationary crop wasn't stable before HOME"
        original, activity = self.pid, top_activity()
        launcher = adb("shell","cmd","package","resolve-activity","--brief",
                       "-a","android.intent.action.MAIN","-c","android.intent.category.HOME")
        launcher = launcher.strip().splitlines()[-1].split("/")[0]
        assert "." in launcher and launcher != PACKAGE, f"invalid HOME component: {launcher}"
        start = self.log.count()
        adb("shell","input","keyevent","KEYCODE_HOME")
        home = self.until(lambda: next((s for s in [self.focus_window()] if launcher+"/" in s), None),
                          18,"HOME never focused the launcher")
        assert self.process()==original, "HOME killed EON"
        time.sleep(5)
        assert launcher+"/" in self.focus_window() and self.process()==original
        adb("shell","am","start","-W","-a","android.intent.action.MAIN",
            "-c","android.intent.category.LAUNCHER","-n",self.activity,timeout=45)
        self.until(self.focus,18,"launcher relaunch never restored EON focus")
        assert self.process()==original and top_activity()==activity, "new process or activity"
        first = capture("B1")
        time.sleep(3)
        settled = capture("B2")
        after = self.log.count()
        assert probe(after,"REUSE",15) == warm, "foreground didn't reuse original ground raster"
        observed = list(self.log.fresh(original,start))
        assert not any(s.startswith(("EON ANDROID START ","EON GROUND PROBE POST "))
                       for s in observed), "restart or rebake before first touch"
        d1,d2 = ground_change(a,first),ground_change(a,settled)
        print(f"EON GROUND HOME pid={original} activity={activity} launcher={home} "
              f"reuse={warm} pixel_change={d1:.6f}/{d2:.6f}",flush=True)
        assert d1==d2==0, "ground appeared different immediately or remained different after HOME"

        swipe = self.log.count()
        self.pan_until_crossed(swipe,activity,top_activity)
        post = probe(swipe,"POST",20,cx=1)
        assert int(GROUND.fullmatch(post)[2]) > int(GROUND.fullmatch(warm)[2])
        self.until(lambda: ground_change(a,capture("C-neighbor"),12)>.01,10,
                   "adjacent tile selected but visible raster did not move")
        self.frame("history_return",view="map",year=116,season=1,region=95)
        assert top_activity()==activity
        assert not any(s.startswith("EON ANDROID START ") for s in self.log.fresh(original,swipe))
        print(f"EON GROUND HOME PAN pid={original} raster={post}",flush=True)

    def run(self, ground_resume=False):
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
        approach=a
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
        if ground_resume:
            self.frame("history_return",a,view="map",year=116,season=1,region=95)
            self.ground_resume(approach)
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
    parser.add_argument("--ground-resume",action="store_true",help="also check stationary ground through HOME")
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
            Game(entry,args.out).run(ground_resume=args.ground_resume)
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
