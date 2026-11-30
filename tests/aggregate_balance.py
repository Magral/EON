#!/usr/bin/env python3
"""Aggregate a sharded 1000-world x 1000-year EON balance audit."""
import csv
import glob
import os
import re
import sys

root = sys.argv[1]
summaries = sorted(glob.glob(os.path.join(root, "g16-balance-*", "summary.txt")))
reports = sorted(glob.glob(os.path.join(root, "g16-balance-*", "worlds.tsv")))
if len(summaries) != 63 or len(reports) != 63:
    raise SystemExit(f"expected 63 shard reports, found {len(summaries)} summaries and {len(reports)} TSVs")

world_count = years = sapience = survivors = 0
eras = {}
outcomes = {}
rows = []
header = None
for summary_path in summaries:
    text = open(summary_path, encoding="utf-8").read()
    match = re.search(r"^(\d+) worlds over (\d+) years, sapience (\d+), survivors (\d+)$", text, re.M)
    if not match:
        raise SystemExit(f"missing balance summary in {summary_path}")
    shard_worlds, shard_years, shard_sapience, shard_survivors = map(int, match.groups())
    if shard_years != 1000:
        raise SystemExit(f"{summary_path}: expected 1000 years, got {shard_years}")
    world_count += shard_worlds
    years += shard_worlds * shard_years
    sapience += shard_sapience
    survivors += shard_survivors
    for name, value in re.findall(r"^([a-z_]+): (\d+)$", text, re.M):
        target = eras if name in {"agrarian", "industrial", "scientific", "information", "prespace"} else outcomes
        target[name] = target.get(name, 0) + int(value)

for report_path in reports:
    with open(report_path, encoding="utf-8", newline="") as stream:
        reader = csv.reader(stream, delimiter="\t")
        shard_header = next(reader, None)
        if header is None:
            header = shard_header
        elif shard_header != header:
            raise SystemExit(f"inconsistent TSV header in {report_path}")
        rows.extend(list(reader))

if world_count != 1000 or len(rows) != 1000 or years != 1_000_000:
    raise SystemExit(f"expected 1000 worlds x 1000 years; got {world_count} worlds, {years} world-years, {len(rows)} rows")
seeds = [row[0] for row in rows]
if len(set(seeds)) != 1000:
    raise SystemExit("the mass audit did not cover 1000 unique seeds")

minimum_eras = {"agrarian": 500, "industrial": 250, "scientific": 250, "information": 200, "prespace": 200}
minimum_outcomes = {"sustainable": 100, "fragile": 100, "collapse": 1, "unrealized": 200, "pending": 100}
for name, minimum in minimum_eras.items():
    actual = eras.get(name, 0)
    if actual < minimum:
        raise SystemExit(f"development threshold failed: {name} reached in {actual}/1000 worlds, minimum {minimum}")
if sum(outcomes.values()) != 1000:
    raise SystemExit(f"outcome counts total {sum(outcomes.values())}, expected 1000")
for name, minimum in minimum_outcomes.items():
    actual = outcomes.get(name, 0)
    if actual < minimum:
        raise SystemExit(f"outcome threshold failed: {name} occurred in {actual}/1000 worlds, minimum {minimum}")

with open(os.path.join(root, "g16-1000x1000-worlds.tsv"), "w", encoding="utf-8", newline="") as stream:
    writer = csv.writer(stream, delimiter="\t", lineterminator="\n")
    writer.writerow(header)
    writer.writerows(rows)
with open(os.path.join(root, "g16-1000x1000-summary.txt"), "w", encoding="utf-8") as stream:
    stream.write("1000 unique seeds x 1000 years = 1,000,000 world-years\n")
    stream.write(f"worlds={world_count} sapience={sapience} survivors={survivors}\n")
    for name, value in eras.items():
        stream.write(f"era_{name}={value}/1000\n")
    for name, value in outcomes.items():
        stream.write(f"outcome_{name}={value}/1000\n")
print("G16 BALANCE AUDIT PASSED: 1000 unique seeds x 1000 years")
print(f"sapience={sapience}/1000 survivors={survivors}/1000")
print("eras " + " ".join(f"{name}={eras.get(name, 0)}" for name in minimum_eras))
print("outcomes " + " ".join(f"{name}={outcomes.get(name, 0)}" for name in sorted(outcomes)))
