#!/usr/bin/env python3
"""Validate or compare existing EON balance shards without running simulations."""
import argparse
import collections
import csv
import json
from pathlib import Path
import re
import statistics

eras = ("agrarian", "industrial", "scientific", "information", "prespace")
outcomes = ("sustainable", "fragile", "collapse", "extinction", "unrealized", "pending")
keys = ("sapience_year", "outcome_year") + tuple(era + "_year" for era in eras)

def check(test, why):
    if not test:
        raise SystemExit(why)


def read_shards(root, world_indices, years, comparison=False):
    rows = {}
    seeds, counts = set(), collections.Counter()
    diversity = collections.defaultdict(collections.Counter)
    species_at_horizon = []
    for path in sorted(root.glob("*/worlds.tsv")):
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
                check(all(val is None or 1 <= val <= years for val in year.values()),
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
                living_species = int(row["living_species"])
                check(living_species >= 0, f"{path}: negative living species count for {seed}")
                species_at_horizon.append(living_species)
                if comparison:
                    roles = set(filter(None, row["founder_roles"].split(",")))
                    lineages = set(filter(None, row["founder_lineages"].split(",")))
                    peak = int(row["peak_population"])
                    gap = int(row["longest_without_society_after_emergence"])
                    check(peak >= 0 and 0 <= gap <= years, f"{path}: inconsistent peak or society gap for {seed}")
                    rows[seed] = (year["sapience_year"], living > 0, kind, peak, roles, lineages, gap, living_species)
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
                  (local["worlds"], years, local["sapience"], local["survivors"]),
                  f"{path}: summary totals do not match TSV")
            reported = {key: int(count) for key, count in re.findall(r"^([a-z_]+): (\d+)$", summary, re.M)}
            check(all(reported.get(key) == local[key] for key in eras + outcomes),
                  f"{path}: era/outcome summary does not match TSV")
            counts.update(local)
    expected = {index * 104729 % 2147483647 for index in world_indices}
    check(seeds == expected, f"coverage: missing {len(expected - seeds)} / unexpected {len(seeds - expected)} seeds")
    return {
        "worlds": counts["worlds"], "years_per_world": years,
        "sapience": counts["sapience"], "survivors": counts["survivors"],
        "eras": {key: counts[key] for key in eras},
        "outcomes": {key: counts[key] for key in outcomes},
        "living_species_at_horizon": {
            "min": min(species_at_horizon),
            "median": statistics.median(species_at_horizon),
            "max": max(species_at_horizon),
            "worlds_without_living_species": species_at_horizon.count(0)
        },
        "worlds_by_founder_or_economy": diversity
    }, rows


def paired(old, new):
    check(old.keys() == new.keys(), "different seed sets; cannot pair")
    comparable = sorted(old)
    sapience, survivor, outcome, peak, roles, lineages, gap, species = range(8)
    emerged = [s for s in comparable if old[s][sapience] is not None and new[s][sapience] is not None]
    ratios = [new[s][peak] / old[s][peak] for s in comparable if old[s][peak] > 0]
    species_deltas = [new[s][species] - old[s][species] for s in comparable]
    return {
        "living_species_delta_at_horizon": {
            "median": statistics.median(species_deltas) if species_deltas else None,
            "worlds_with_fewer": sum(delta < 0 for delta in species_deltas),
            "worlds_with_more": sum(delta > 0 for delta in species_deltas),
            "newly_lifeless_seeds": [s for s in comparable if old[s][species] and not new[s][species]],
            "recovered_biosphere_seeds": [s for s in comparable if not old[s][species] and new[s][species]]
        },
        "gained_sapience_seeds": [s for s in comparable if not old[s][sapience] and new[s][sapience]],
        "lost_sapience_seeds": [s for s in comparable if old[s][sapience] and not new[s][sapience]],
        "gained_survivor_seeds": [s for s in comparable if not old[s][survivor] and new[s][survivor]],
        "lost_survivor_seeds": [s for s in comparable if old[s][survivor] and not new[s][survivor]],
        "median_sapience_year_delta": statistics.median(new[s][sapience] - old[s][sapience] for s in emerged)
            if emerged else None,
        "peak_population_ratio_samples": len(ratios),
        "median_peak_population_ratio": statistics.median(ratios) if ratios else None,
        "worlds_with_peak_population_at_least_double": sum(r >= 2 for r in ratios),
        "outcome_transitions": collections.Counter(f"{old[s][outcome]}->{new[s][outcome]}" for s in comparable),
        "worlds_with_changed_founder_roles": sum(old[s][roles] != new[s][roles] for s in emerged),
        "worlds_with_changed_founder_lineages": sum(old[s][lineages] != new[s][lineages] for s in emerged),
        "worlds_with_25_year_society_gap": {
            "baseline": sum(old[s][gap] >= 25 for s in comparable),
            "candidate": sum(new[s][gap] >= 25 for s in comparable)
        }
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path, help="existing candidate shards")
    parser.add_argument("--baseline", type=Path, help="compare against existing shards from another commit")
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--worlds", type=int, help="first N consecutive world indexes (default: 64)")
    selection.add_argument("--indices", type=int, nargs="+", help="explicit world indexes for a focused sample")
    parser.add_argument("--years", type=int, default=1000)
    args = parser.parse_args()
    if (args.worlds is not None and args.worlds < 1) or args.years < 1:
        parser.error("--worlds and --years must be positive")
    if args.indices is not None and (len(args.indices) != len(set(args.indices)) or
                                     not all(1 <= i < 2147483646 for i in args.indices)):
        parser.error("--indices must contain distinct positive world indexes below 2147483646")
    world_indices = sorted(args.indices) if args.indices is not None else range(1, (args.worlds or 64) + 1)
    try:
        candidate, new = read_shards(args.root, world_indices, args.years, comparison=args.baseline is not None)
        if args.baseline is not None:
            baseline, old = read_shards(args.baseline, world_indices, args.years, comparison=True)
            candidate = {"baseline": baseline, "candidate": candidate, "paired": paired(old, new)}
        if args.indices is not None:
            candidate["sample_world_indices"] = world_indices
    except (OSError, KeyError, ValueError, csv.Error) as err:
        parser.exit(1, f"invalid balance report: {err}\n")
    print(json.dumps(candidate, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
