#!/usr/bin/env python3
"""Summarize only the EON SurfaceView from a local SurfaceFlinger timestats dump."""
import argparse
import collections
import json
import re
from pathlib import Path

PACKAGE = "com.magral.eon"
LAYER = re.compile(r"(?m)^[ \t]*layerName[ \t]*=[ \t]*([^\r\n]+)")
HIST = re.compile(r"(?im)^[ \t]*(?:present2present|presentToPresent) histogram[^:\r\n]*:[ \t]*\n")
BUCKET_ROW = re.compile(r"\s*(?:\d+ms=\d+\s*)+")


def histogram(section):
    headers = list(HIST.finditer(section))
    if len(headers) != 1:
        raise ValueError("срез EON не содержит ровно одной гистограммы показа кадров")
    buckets = {}
    for line in section[headers[0].end():].splitlines():
        if not BUCKET_ROW.fullmatch(line):
            break
        for ms, count in re.findall(r"(\d+)ms=(\d+)", line):
            duration = int(ms)
            if duration in buckets:
                raise ValueError("дублируется интервал в одной гистограмме")
            buckets[duration] = int(count)
    if not buckets or not sum(buckets.values()):
        raise ValueError("гистограмма показа кадров пуста")
    return buckets


def field(section, key, pattern):
    m = re.search(rf"(?m)^[ \t]*{key}[ \t]*=[ \t]*({pattern})[ \t]*$", section)
    return m.group(1).strip() if m else None


def percentile(buckets, p):
    rank = (sum(buckets.values()) * p + 99) // 100
    cumulative = 0
    for ms, count in sorted(buckets.items()):
        cumulative += count
        if cumulative >= rank:
            return ms
    raise ValueError("пустая гистограмма")


def summarize(raw, selected_layer=None):
    raw = raw.replace("\r\n", "\n")
    matches = list(LAYER.finditer(raw))
    sections = collections.defaultdict(list)
    for i, m in enumerate(matches):
        name = m[1].strip()
        if not name.startswith((f"SurfaceView[{PACKAGE}/", f"SurfaceView - {PACKAGE}/")):
            continue
        end = matches[i + 1].start() if i + 1 < len(matches) else len(raw)
        body = raw[m.end():end]
        package = field(body, "packageName", r"[^\n]+")
        if package and package != PACKAGE:
            continue
        # AOSP prints refresh/render rates immediately before layerName, not after.
        start = matches[i - 1].end() if i else 0
        prefix = raw[start:m.start()].split("\n\n")[-1]
        sections[name].append((prefix, body))
    if not sections:
        raise ValueError("нет игровой поверхности EON; проверьте, что EON виден на экране")
    if selected_layer is None:
        if len(sections) != 1:
            raise ValueError("несколько игровых поверхностей EON; повторите замер или задайте --layer: "
                             + " | ".join(sorted(sections)))
        selected_layer = next(iter(sections))
    elif selected_layer not in sections:
        raise ValueError("указанная поверхность EON не найдена")
    merged = collections.Counter()
    slices = []
    for prefix, section in sections[selected_layer]:
        buckets = histogram(section)
        merged.update(buckets)
        refresh = field(prefix, "displayRefreshRate", r"\d+ fps")
        render = field(prefix, "renderRate", r"\d+ fps")
        frames = field(section, "totalFrames", r"\d+")
        average = field(section, "averageFPS", r"\d+(?:\.\d+)?")
        slices.append({
            "display_refresh_hz": int(refresh.split()[0]) if refresh else None,
            "render_rate_hz": int(render.split()[0]) if render else None,
            "reported_frames": int(frames) if frames else None,
            "reported_average_fps": float(average) if average else None,
            "histogram_count": sum(buckets.values()),
        })
    count = sum(merged.values())
    if count < 100:
        raise ValueError(f"только {count} интервалов: недостаточно для p99, повторите замер")
    return {
        "source": "Android SurfaceFlinger timestats; histogram estimate, not a pass/fail",
        "layer": selected_layer,
        "histogram_count": count,
        "present_interval_bucket_ms": {"p50": percentile(merged, 50),
                                       "p95": percentile(merged, 95),
                                       "p99": percentile(merged, 99)},
        "histogram": dict(sorted(merged.items())),
        "slices": slices,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dump", type=Path, help="локальный текст --timestats -dump")
    parser.add_argument("--layer", help="точное имя поверхности EON при нескольких совпадениях")
    args = parser.parse_args()
    try:
        answer = summarize(args.dump.read_text(encoding="utf-8"), args.layer)
    except (OSError, UnicodeError, ValueError) as exc:
        parser.exit(2, f"{exc}\n")
    print(json.dumps(answer, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
