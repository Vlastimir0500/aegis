"""Validate a fresh aegis-bench report, optionally replaying a committed baseline.

Usage: python tools/check_benchmark.py build/benchmark.json --reference docs/results/benchmark.json
"""
import argparse
from itertools import product
import json
import math
from pathlib import Path
import sys

FAMILIES = ("matched", "activation", "logistic", "memorizer", "erratic")
DESIGN = ("activation", "logistic")
ADAPTIVE = "AEGIS adaptive"
MAIN = (ADAPTIVE, "Original report policy", "Fixed highlight", "Step-by-step tutorial",
        "Rehearsal without help", "Timetable fading", "Two-in-a-row staircase")
ABLATIONS = (ADAPTIVE, "– help counts as failure", "– single parameter set",
             "– no memorized state", "– fixed seven-day half-life", "– no hysteresis or back-off",
             "– wait never stretches", "– help does not wait")
THRESHOLDS = tuple("fade thresholds " + d for d in ("-0.15", "-0.08", "0.0", "+0.08", "+0.15"))
PLANNERS = ("Model-based planner", "Rotation", "Random", "Weakest first", "One at a time")
ESTIMATORS = ("AEGIS three-state mixture", "Classic BKT, help = failure", "Running average",
              "Constant (best possible)")

# Rows are keyed by experimental conditions, independent of serialization order.
GRIDS = {
    "main": dict(family=FAMILIES, arm=MAIN),
    "ablations": dict(family=FAMILIES, arm=ABLATIONS),
    "thresholds": dict(family=DESIGN, arm=THRESHOLDS),
    "sensitivity": dict(family=DESIGN, watching=(0.3, 0.6, 1, 1.4),
                        errorLearning=(0.3, 0.6, 1), arm=MAIN),
    "planning": dict(family=FAMILIES, schedule=("15 sessions in 3 weeks", "6 sessions in 2 weeks"),
                     arm=PLANNERS),
    "estimation": dict(family=FAMILIES, estimator=ESTIMATORS),
    "touch": dict(sd=(5, 9, 13, 17), bias=(0, 8), heavyTails=(False, True)),
    "detection": dict(trueSensitivity=(0, 1, 2), items=(8, 16, 32, 96)),
}
FULL = ("practicedNow", "newNow", "newWeek", "newMonth", "wholeTaskWeek", "helpPerStep",
        "errorsPerStep", "aloneAtEnd", "reversals", "aegisAdvantageWeek")
STATS = {
    "main": FULL, "ablations": FULL, "thresholds": FULL,
    "sensitivity": ("newWeek", "errorsPerStep", "helpPerStep", "aegisAdvantageWeek"),
    "planning": ("week", "month", "errorsPerStep", "plannerAdvantageMonth"),
}
SCALARS = {
    "estimation": ("rmse", "bias", "brier", "auc"),
    "touch": ("miss44", "missSpreadOnly", "missAegis", "meanSize"),
    "detection": ("meanEstimate", "sdEstimate"),
    **{k: ("helpedWhenAble", "aloneWhenStuck", "errorsWorstTenth")
       for k in ("main", "ablations", "thresholds")},
}
BOUNDS = {
    "helpPerStep": (0, 3), "reversals": (0, 100), "meanSize": (60, 92), "bias": (-1, 1),
    "meanEstimate": (-10, 10), "sdEstimate": (0, 10),
    "aegisAdvantageWeek": (-1, 1), "plannerAdvantageMonth": (-1, 1),
}


def require(ok, detail):
    if not ok:
        raise ValueError(detail)


def numeric(value, name, low=0, high=1):
    require(type(value) in (float, int) and math.isfinite(value)
            and low - 1e-12 <= value <= high + 1e-12, f"{name} out of range: {value!r}")
    return value


def check_grid(name, rows, axes):
    require(isinstance(rows, list), f"{name} must be a list")
    missing = set(product(*axes.values()))
    indexed = {}
    for row in rows:
        key = tuple(row[k] for k in axes)
        location = f"{name}{key}"
        for k, possible in axes.items():
            # Python treats true and 1 as identical dictionary keys.
            require(type(row[k]) is type(possible[0]) or
                    (type(possible[0]) in (int, float) and type(row[k]) in (int, float)),
                    f"{location}: invalid {k} type")
        require(key in missing, f"{location}: duplicate or unexpected condition")
        missing.remove(key)
        indexed[key] = row
        for k in STATS.get(name, ()):
            lo, hi = BOUNDS.get(k, (0, 1))
            numeric(row[k]["mean"], f"{location}.{k}.mean", lo, hi)
            numeric(row[k]["ci"], f"{location}.{k}.ci", 0, hi - lo)
        for k in SCALARS.get(name, ()):
            numeric(row[k], f"{location}.{k}", *BOUNDS.get(k, (0, 1)))
    require(not missing, f"{name}: missing {len(missing)} conditions")
    return indexed


def validate(report):
    require(report["learnersPerFamily"] == 1000, "Expected 1,000 learners per family")
    grids = {name: check_grid(name, report[name], axes) for name, axes in GRIDS.items()}
    for name in STATS:
        outcome, delta = ("month", "plannerAdvantageMonth") if name == "planning" else ("newWeek", "aegisAdvantageWeek")
        ref = {"planning": PLANNERS[0], "thresholds": THRESHOLDS[2]}.get(name, ADAPTIVE)
        for key, row in grids[name].items():
            baseline = grids[name][key[:-1] + (ref,)]
            difference = baseline[outcome]["mean"] - row[outcome]["mean"]
            require(abs(difference - row[delta]["mean"]) <= 1e-10, f"{name}{key}: inconsistent paired delta")
            if key[-1] == ref:
                require(row[delta]["ci"] == 0, f"{name}{key}: nonzero self-comparison uncertainty")
    for family in FAMILIES:
        key = (family, ADAPTIVE)
        require(grids["main"][key] == grids["ablations"][key], f"{family}: baseline changed in ablations")
    performance = report["performance"]
    require(isinstance(performance["platform"], str) and performance["platform"].strip(), "Missing platform")
    for key in ("observeMicroseconds", "fullTaskMicroseconds", "cueMicroseconds", "learnerBytes"):
        require(numeric(performance[key], key, 0, math.inf) > 0, f"Missing measurement for {key}")
    return grids


def replay(fresh, reference):
    # Allow libm and summation differences much smaller than the printed precision.
    # The optional external corpus and hardware-dependent performance are separate.
    for name, rows in fresh.items():
        for key, row in rows.items():
            old = reference[name][key]
            for metric in STATS.get(name, ()) + SCALARS.get(name, ()):
                a, b = row[metric], old[metric]
                for field in (("mean", "ci") if isinstance(a, dict) else (None,)):
                    v, expected = (a[field], b[field]) if field else (a, b)
                    require(math.isclose(v, expected, abs_tol=1e-7, rel_tol=1e-8),
                            f"{name}{key}.{metric}.{field or 'value'}: {v} vs {expected}")


def read(path):
    return validate(json.loads(path.read_text(encoding="utf-8")))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("--reference", type=Path)
    args = parser.parse_args()
    try:
        fresh = read(args.report)
        if args.reference:
            require(not args.report.samefile(args.reference), "Replay requires two different files")
            replay(fresh, read(args.reference))
    except (OSError, ValueError, KeyError, TypeError, OverflowError) as error:
        sys.exit(f"Benchmark validation failed: {error}")
    print(f"Validated {sum(map(len, fresh.values()))} simulation rows across {len(fresh)} experiments.")
    if args.reference:
        print("Seeded metrics match the reference. Performance and optional external data are excluded from replay.")
