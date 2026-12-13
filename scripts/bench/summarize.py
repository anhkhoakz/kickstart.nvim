#!/usr/bin/env python3
"""Summarize benchmark results.

Usage:
  summarize.py <dir>            # <scenario>_<n>.tsv mark files inside <dir>
  summarize.py <hyperfine.json> # median/min/max wall time per command
"""
import sys
import glob
import os
import statistics
import collections
import json


def summarize_hyperfine(path: str) -> int:
    with open(path) as fh:
        data = json.load(fh)
    print(f"\n{path}")
    print(f"  {'scenario':<14}{'median':>10}{'min':>10}{'max':>10}{'stdev':>9}  runs")
    for result in data["results"]:
        times = sorted(
            m["time_wall_clock"]["value"] * 1000
            for m in result["measurements"]
            if m.get("time_wall_clock")
        )
        if not times:
            continue
        stdev = statistics.stdev(times) if len(times) > 1 else 0.0
        print(
            f"  {result['name']:<14}{statistics.median(times):>10.1f}"
            f"{min(times):>10.1f}{max(times):>10.1f}{stdev:>9.1f}  {len(times)}"
        )
    return 0


def summarize_marks(pattern: str) -> int:
    groups: dict[str, dict[str, list[float]]] = collections.defaultdict(dict)
    for path in sorted(glob.glob(os.path.join(pattern))):
        base = os.path.basename(path)
        scenario, rest = base.split("_", 1)
        if not rest[0].isdigit():
            scenario = base.rsplit("_", 2)[0]
        rows = {}
        with open(path) as fh:
            for line in fh:
                line = line.rstrip("\n")
                if not line:
                    continue
                name, value = line.split("\t")
                rows[name] = float(value)
        groups[scenario][base] = rows

    for scenario in sorted(groups):
        runs = list(groups[scenario].values())
        keys = sorted({k for r in runs for k in r})
        print(f"\n{scenario}  ({len(runs)} runs)")
        print(f"  {'mark':<14}{'median':>10}{'min':>10}{'max':>10}  present")
        for key in keys:
            vals = [r[key] for r in runs if key in r]
            if not vals:
                continue
            print(
                f"  {key:<14}{statistics.median(vals):>10.1f}"
                f"{min(vals):>10.1f}{max(vals):>10.1f}  {len(vals)}/{len(runs)}"
            )
    return 0


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    if sys.argv[1].endswith(".json"):
        return summarize_hyperfine(sys.argv[1])
    return summarize_marks(sys.argv[1])


if __name__ == "__main__":
    sys.exit(main())
