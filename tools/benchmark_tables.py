"""Fills the tables in docs/BENCHMARKS.md from docs/results/benchmark.json.

Text between `<!-- table:NAME -->` and `<!-- end -->` is replaced, so no number
in those tables is typed by hand.  Usage: python tools/benchmark_tables.py
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
DATA = json.loads((ROOT / "docs/results/benchmark.json").read_text(encoding="utf-8"))


def table(head, rows):
    out = ["| " + " | ".join(head) + " |", "|" + "---|" * len(head)]
    return "\n".join(out + ["| " + " | ".join(str(c) for c in r) + " |" for r in rows])


def signed(v):
    return f"{v['mean']:+.3f} ± {v['ci']:.3f}"


def unique(rows, key):
    return list(dict.fromkeys(r[key] for r in rows))


def advantage(rows):
    families = unique(rows, "family")
    arms = [a for a in unique(rows, "arm") if a != "AEGIS adaptive"]
    at = {(r["arm"], r["family"]): r for r in rows}
    return table(["AEGIS minus…", *families], [[a, *(signed(at[a, f]["aegisAdvantageWeek"]) for f in families)] for a in arms])


def costs(rows):
    def span(arm, pick, digits=2):
        v = [pick(r) for r in rows if r["arm"] == arm]
        return f"{min(v):.{digits}f} to {max(v):.{digits}f}"
    return table(["Arm", "Errors per step", "Help level per step", "Direction changes per 100", "Help shown when able", "Alone when stuck"], [
        [a, span(a, lambda r: r["errorsPerStep"]["mean"]), span(a, lambda r: r["helpPerStep"]["mean"]),
         span(a, lambda r: r["reversals"]["mean"], 1), span(a, lambda r: r["helpedWhenAble"]), span(a, lambda r: r["aloneWhenStuck"])]
        for a in unique(rows, "arm")])


def sensitivity():
    rows = DATA["sensitivity"]
    out = []
    for a in unique(rows, "arm"):
        if a == "AEGIS adaptive":
            continue
        v = [r["aegisAdvantageWeek"]["mean"] for r in rows if r["arm"] == a]
        out.append([a, f"{min(v):+.3f}", f"{max(v):+.3f}", f"{sum(x > 0 for x in v)} of {len(v)}"])
    return table(["AEGIS minus…", "Worst setting", "Best setting", "Settings where AEGIS is ahead"], out)


def thresholds():
    return table(["Family", "Setting", "New layout, 1 week", "Errors per step", "Help per step"], [
        [r["family"], r["arm"], f"{r['newWeek']['mean']:.3f}", f"{r['errorsPerStep']['mean']:.3f}", f"{r['helpPerStep']['mean']:.2f}"]
        for r in DATA["thresholds"]])


def estimation():
    return table(["Family", "Estimator", "RMSE", "Bias", "AUC"], [
        [r["family"], r["estimator"], f"{r['rmse']:.3f}", f"{r['bias']:+.3f}", f"{r['auc']:.2f}"] for r in DATA["estimation"]])


def touch():
    return table(["Spread (pt)", "Bias (pt)", "Stray touches", "Fixed 44 pt", "Spread-only rule", "AEGIS", "AEGIS mean size"], [
        [r["sd"], r["bias"], "yes" if r["heavyTails"] else "no", f"{r['miss44']:.1%}", f"{r['missSpreadOnly']:.1%}", f"{r['missAegis']:.1%}", f"{r['meanSize']:.0f}"]
        for r in DATA["touch"]])


def detection():
    return table(["True d′", "Messages", "Mean estimate", "SD of estimate"], [
        [r["trueSensitivity"], r["items"], f"{r['meanEstimate']:.2f}", f"{r['sdEstimate']:.2f}"] for r in DATA["detection"]])


def planning():
    out = []
    for r in DATA["planning"]:
        if r["arm"] != "Model-based planner":
            out.append([r["schedule"], r["family"], r["arm"], signed(r["plannerAdvantageMonth"]), f"{r['errorsPerStep']['mean']:.3f}"])
        else:
            out.append([r["schedule"], r["family"], "**Model-based planner**", f"{r['month']['mean']:.3f} (reference)", f"{r['errorsPerStep']['mean']:.3f}"])
    return table(["Schedule", "Family", "Choice of rehearsal", "Planner minus this, after a month", "Errors per step"], out)


def performance():
    p = DATA["performance"]
    return table(["Operation", "Result"], [
        ["One belief update and policy decision", f"{p['observeMicroseconds']:.2f} µs"],
        ["One complete rehearsal", f"{p['fullTaskMicroseconds']:.0f} µs"],
        ["Finding cues in one message", f"{p['cueMicroseconds']:.0f} µs"],
        ["Saved data after 200 rehearsals", f"{p['learnerBytes'] / 1000:.0f} KB"]])


TABLES = {
    "planning": planning, "performance": performance,
    "advantage": lambda: advantage(DATA["main"]), "costs": lambda: costs(DATA["main"]),
    "ablation": lambda: advantage(DATA["ablations"]), "ablationcosts": lambda: costs(DATA["ablations"]),
    "sensitivity": sensitivity, "thresholds": thresholds, "estimation": estimation, "touch": touch, "detection": detection,
}

if __name__ == "__main__":
    path = ROOT / "docs/BENCHMARKS.md"
    text = path.read_text(encoding="utf-8")
    text = re.sub(r"(<!-- table:(\w+) -->\n).*?(<!-- end -->)",
                  lambda m: m[1] + "\n" + TABLES[m[2]]() + "\n\n" + m[3], text, flags=re.S)
    path.write_text(text, encoding="utf-8", newline="\n")
    print("tables written")
