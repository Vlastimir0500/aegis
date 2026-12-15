"""Common evidence contracts. Only unfiltered successful runs can satisfy them."""
import hashlib
import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PORTABLE = ("structure", "contrast", "tooling", "parse", "swift-tests", "release", "planner", "benchmark", "replay")
NATIVE = ("engine", "mac", "ios-build", "iphone", "ipad")
DEVICES = ("mac", "iphone", "ipad")


def check(condition, message):
    if not condition:
        raise ValueError(message)


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, encoding="utf-8").strip()


def source_tests():
    n = sum(len(re.findall(r"(?m)^\s*@Test\b", f.read_text(encoding="utf8"))) for f in (ROOT / "Tests").rglob("*.swift"))
    check(n >= 119, "Missing engine tests")
    return n


def swift_count(log):
    log = re.sub(r"\x1b\[[0-9;]*m", "", log)
    counts = re.findall(r"Test run with (\d+) tests? (?:in \d+ suites? )?passed", log)
    check(len(counts) == 1 and int(counts[0]) == source_tests(), "Incomplete Swift Testing run")
    check(not re.search(r"(?im)\btest .*?\b(?:skipped|failed)\b|[1-9]\d* tests? skipped", log), "Skipped engine test")
    return int(counts[-1])


def names(device):
    source = (ROOT / "AEGISUITests/AEGISUITests.swift").read_text(encoding="utf8")
    other = "iOS" if device == "mac" else "macOS"
    source = re.sub(r"#if os\(" + other + r"\).*?#endif", "", source, flags=re.S)
    methods = re.findall(r"func (test\w+)\(", source)
    check(len(methods) >= (10 if device == "mac" else 17), "Missing UI coverage")
    return sorted(methods)


def ui_passed(log, device, subset=None):
    expected = sorted(subset or names(device))
    actual = sorted(re.findall(r"Test Case '[^\n]+ (test\w+)\]' passed", log))
    check(actual == expected, f"{device} incomplete. Missing {sorted(set(expected)-set(actual))}")
    check(re.search(fr"Executed {len(expected)} tests?, with 0 failures", log), f"No clean XCTest summary on {device}")
    check(not re.search(r"Test Case .* (skipped|failed)|^AUDIT \[", log, re.M), f"Unresolved finding on {device}")
    return actual


def manifest(folder):
    return {p.relative_to(folder).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(folder.rglob("*")) if p.is_file() and p != folder / "record.json"}


def save(folder, results, **extra):
    data = dict(schema=1, commit=git("rev-parse", "HEAD"),
                clean=not git("status", "--porcelain", "--untracked-files=all"),
                gates=results, files=manifest(folder), **extra)
    (folder / "record.json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf8")


def validate(folder, commit, kind):
    record = json.loads((folder / "record.json").read_text(encoding="utf8"))
    check(record["schema"] == 1 and record["commit"] == commit and record["clean"] is True and not record.get("started_dirty"),
          f"{kind} is outdated or from a modified checkout")
    check(record["files"] == manifest(folder), f"Changed or missing {kind} files")
    expected = PORTABLE if kind == "portable" else NATIVE
    check(record["gates"] == dict.fromkeys(expected, "passed"), f"Incomplete or failed {kind} gates")
    for gate in expected:
        check((folder / (gate + ".log")).stat().st_size > 0, f"Empty {gate} log")
    read = lambda f: (folder / f).read_text(encoding="utf8", errors="replace")
    if kind == "portable":
        import check_benchmark as bench
        swift_count(read("swift-tests.log"))
        check(re.search(r"Ran [1-9]\d* tests?", read("tooling.log")) and "OK" in read("tooling.log") and "skipped=" not in read("tooling.log"),
              "Tooling tests must complete without skips")
        check("activation" in read("planner.log") and "logistic" in read("planner.log"), "Incomplete planner report")
        bench.replay(bench.read(folder / "benchmark.json"), bench.read(ROOT / "docs/results/benchmark.json"))
    else:
        check(re.match(r"Xcode 27(?:\.|\n)", read("versions.txt")), "Requires Xcode 27")
        check(record["tests"] == [] and set(record["platforms"]) == {"engine", *DEVICES}, "Filtered Apple evidence")
        swift_count(read("engine.log"))
        check("** TEST BUILD SUCCEEDED **" in read("ios-build.log") or "** BUILD SUCCEEDED **" in read("ios-build.log"),
              "Missing iOS build confirmation")
        for device in DEVICES:
            ui_passed(read(device + ".log"), device)
            for shot in ("01-home", "06-finale", "14-summary", "33-check-link", "34-marked-words", "35-recovery-steps"):
                pics = list((folder / device).glob(shot + "*.jpg"))
                check(pics and all(p.read_bytes()[:3] == b"\xff\xd8\xff" for p in pics), f"Missing {device} {shot}")
    return record
