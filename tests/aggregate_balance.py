#!/usr/bin/env python3
"""Read existing EON balance shards; no simulation or default release gate."""
import argparse
import collections
import csv
import json
from pathlib import Path
import re

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("root", type=Path)
parser.add_argument("--worlds", type=int, default=64)
parser.add_argument("--years", type=int, default=1000)
args = parser.parse_args()
eras = ("agrarian", "industrial", "scientific", "information", "prespace")
outcomes = ("sustainable", "fragile", "collapse", "extinction", "unrealized", "pending")
keys = ("sapience_year", "outcome_year") + tuple(era + "_year" for era in eras)
seeds, counts, diversity = set(), collections.Counter(), collections.defaultdict(collections.Counter)
def check(test, why):
    if not test:
        raise SystemExit(why)
for path in sorted(args.root.glob("*/worlds.tsv")):
    with path.open(encoding="utf-8", newline="") as stream:
        r = csv.DictReader(stream, delimiter="\t")
        first = int(path.parent.name.rsplit("-", 1)[-1])
        local = collections.Counter()
        for index, row in enumerate(r, first):
            check(None not in row and None not in row.values(), f"{path}: malformed row {index}")
            seed = int(row["seed"])
            check(seed == index * 104729 % 2147483647 and seed not in seeds,
                  f"{path}: unexpected or repeated seed {seed} (index {index})")
            seeds.add(seed)
            year = {key: int(row[key]) if row[key] else None for key in keys}
            check(all(val is None or 1 <= val <= args.years for val in year.values()),
                  f"{path}: dates out of range for {seed}")
            series = [year["sapience_year"]] + [year[era + "_year"] for era in eras]
            check(all(value is None or (prev is not None and value >= prev)
                      for prev, value in zip(series, series[1:])), f"{path}: invalid era sequence for {seed}")
            kind = row["first_outcome"]
            check(kind in outcomes and (kind == "pending") == (year["outcome_year"] is None),
                  f"{path}: inconsistent outcome for {seed}")
            living, historical = int(row["living_at_horizon"]), int(row["historical_societies"])
            check(0 <= living <= historical and (not living or bool(year["sapience_year"])),
                  f"{path}: inconsistent survivor count for {seed}")
            local["worlds"] += 1
            local["sapience"] += year["sapience_year"] is not None
            local["survivors"] += living > 0
            local[kind] += 1
            for era in eras:
                local[era] += year[era + "_year"] is not None
            for name in ("founder_lineages", "founder_roles", "subsistence_modes"):
                diversity[name].update(set(filter(None, row[name].split(","))))
        summary = (path.parent / "summary.txt").read_text(encoding="utf-8")
        m = re.search(r"^(\d+) worlds over (\d+) years, sapience (\d+), survivors (\d+)$", summary, re.M)
        check(m is not None and tuple(map(int, m.groups())) ==
              (local["worlds"], args.years, local["sapience"], local["survivors"]),
              f"{path}: summary totals do not match TSV")
        reported = {key: int(count) for key, count in re.findall(r"^([a-z_]+): (\d+)$", summary, re.M)}
        check(all(reported.get(key) == local[key] for key in eras + outcomes),
              f"{path}: era/outcome summary does not match TSV")
        counts.update(local)
expected = {index * 104729 % 2147483647 for index in range(1, args.worlds + 1)}
check(seeds == expected, f"coverage: missing {len(expected - seeds)} / unexpected {len(seeds - expected)} seeds")
print(json.dumps({
    "worlds": counts["worlds"], "years_per_world": args.years,
    "sapience": counts["sapience"], "survivors": counts["survivors"],
    "eras": {key: counts[key] for key in eras},
    "outcomes": {key: counts[key] for key in outcomes},
    "worlds_by_founder_or_economy": diversity
}, ensure_ascii=False, indent=2))
