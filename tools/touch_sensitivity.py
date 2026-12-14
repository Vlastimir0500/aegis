"""Independent check of vertical target sizing under selective observation.

Print the markdown table or run with --check to compare it to BENCHMARKS.md.
This is a synthetic model, not data collected by an app.
"""
import argparse
import math
from pathlib import Path
from random import Random
from statistics import mean, median, stdev


def choose_height(hits):
    # Independent translation of MotorModel and TargetSize.suggestion,
    # restricted to the first offer at standard height, with dx fixed at 0.
    n = len(hits)
    if n < 12:
        return 60
    center = median(hits)
    spread = 1.4826 * median(abs(y - center) for y in hits)
    sd = math.sqrt((6 * 7**2 + n * spread**2) / (6 + n))
    need = 2 * abs(center) * n / (6 + n) + math.sqrt(2 * math.pi * math.e) * sd
    return 60 if need <= 64 else 76 if need <= 76 else 92


def experiment(sd, bias, stray):
    # Same random trajectories across conditions. Integrate future misses
    # analytically to isolate Monte Carlo uncertainty in calibration histories.
    rng = Random(77)

    def miss(height):
        def tails(sigma):
            scale = math.sqrt(2) * sigma
            return sum(0.5 * math.erfc((height / 2 + b) / scale) for b in (bias, -bias))
        return (1 - stray) * tails(sd) + stray * tails(2.5 * sd)

    heights, uncensored = [], []
    for _ in range(1000):
        taps = []
        for _ in range(30):
            scale = 2.5 if rng.random() < stray else 1.0
            z = math.sqrt(-2 * math.log(1 - rng.random())) * math.cos(2 * math.pi * rng.random())
            taps.append(bias + sd * scale * z)
        heights.append(choose_height([t for t in taps if abs(t) <= 30]))
        uncensored.append(choose_height([t for t in taps if abs(t) < 200]))
    risks = list(map(miss, heights))
    interval = 1.96 * stdev(risks) / math.sqrt(len(risks))
    return [sd, bias, f"{stray:.0%}", f"{miss(60):.2%}", f"{miss(76):.2%}",
            f"{mean(risks):.2%} ± {interval:.2%}", f"{mean(heights):.1f}",
            f"{mean(map(miss, uncensored)):.2%}"]


def table():
    rows = [["SD (pt)", "Bias (pt)", "Stray", "Fixed 60", "Fixed 76",
             "Adaptive, hits only", "Mean height (pt)", "Adaptive, all taps"], ["---"] * 8]
    rows.extend(experiment(sd, bias, stray)
                for sd in (5, 9, 13, 17) for bias in (0, 8) for stray in (0, 0.1))
    return "\n".join("| " + " | ".join(map(str, row)) + " |" for row in rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    if parser.parse_args().check:
        path = Path(__file__).resolve().parents[1] / "docs/BENCHMARKS.md"
        if table() not in path.read_text(encoding="utf-8"):
            raise SystemExit("Vertical target experiment differs from docs/BENCHMARKS.md")
        print("Reproduced 16 vertical target conditions.")
    else:
        print(table())
