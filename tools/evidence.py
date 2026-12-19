"""Common evidence contracts. Only unfiltered successful runs can satisfy them."""
import hashlib
import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PORTABLE = ("structure", "contrast", "tooling", "parse", "swift-tests", "release", "protection", "planner", "benchmark", "replay")
NATIVE = ("engine", "mac", "ios-build", "iphone", "ipad")
DEVICES = ("mac", "iphone", "ipad")


def check(condition, message):
    if not condition:
        raise ValueError(message)


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, encoding="utf-8").strip()


def source_tests():
    n = sum(len(re.findall(r"(?m)^\s*@Test\b", f.read_text(encoding="utf8"))) for f in (ROOT / "Tests").rglob("*.swift"))
    check(n >= 128, "Missing engine tests")
    return n


def swift_count(log):
    log = re.sub(r"\x1b\[[0-9;]*m", "", log)
    counts = re.findall(r"Test run with (\d+) tests? (?:in \d+ suites? )?passed", log)
    check(len(counts) == 1 and int(counts[0]) == source_tests(), "Incomplete Swift Testing run")
    check(not re.search(r"(?im)\btest .*?\b(?:skipped|failed)\b|[1-9]\d* tests? skipped", log), "Skipped or failed engine test")
    return int(counts[-1])


def names(device):
    source = (ROOT / "AEGISUITests/AEGISUITests.swift").read_text(encoding="utf8")
    other = "iOS" if device == "mac" else "macOS"
    source = re.sub(r"#if os\(" + other + r"\).*?#endif", "", source, flags=re.S)
    methods = re.findall(r"func (test\w+)\(", source)
    check(len(methods) >= (11 if device == "mac" else 20), "Missing UI coverage")
    return sorted(methods)


def ui_passed(log, device, subset=None):
    expected = sorted(subset or names(device))
    actual = sorted(re.findall(r"Test Case '[^\n]+ (test\w+)\]' passed", log))
    check(actual == expected, f"{device} incomplete. Missing {sorted(set(expected)-set(actual))}")
    # A segmented device run must have its own real XCTest summary for each
    # disjoint batch. Never synthesize a combined XCTest count.
    if "AEGIS_SEGMENT [" in log:
        from apple_plan import parts
        chunks = re.split(r"^AEGIS_SEGMENT \[([\w-]+)\]\r?\n", log, flags=re.M)
        schedule = parts([device], [])
        check(subset is None and not chunks[0] and chunks[1::2] == list(schedule),
              f"Unexpected XCTest segments for {device}")
        for name, piece in zip(chunks[1::2], chunks[2::2]):
            ui_passed(piece, device, schedule[name])
    elif "AEGIS_APPEARANCE [" in log:
        check(device in ("iphone", "ipad") and "testDarkAppearance" in expected,
              f"Unexpected appearance split on {device}")
        ordinary = [case for case in expected if case != "testDarkAppearance"]
        batches = {"normal": ordinary} if ordinary else {}
        batches["dark"] = ["testDarkAppearance"]
        chunks = re.split(r"^AEGIS_APPEARANCE \[(normal|dark)\]\r?\n", log, flags=re.M)
        check(not chunks[0] and chunks[1::2] == list(batches) and
              log.count("AEGIS_APPEARANCE [") == len(batches), f"Wrong appearance batches for {device}")
        for name, piece in zip(chunks[1::2], chunks[2::2]):
            ui_passed(piece, device, batches[name])
    else:
        check(re.search(fr"Executed {len(expected)} tests?, with 0 failures", log), f"No clean XCTest summary on {device}")
    check(not re.search(r"Test Case .* (skipped|failed)|^AUDIT \[", log, re.M), f"Unresolved finding on {device}")
    return actual


def checkpoints(device):
    source = (ROOT / "AEGISUITests/AEGISUITests.swift").read_text(encoding="utf8")
    planned = re.findall(r'try audit\("([\w-]+)"\)', source)
    expected = [name for name in planned if name.startswith("mac-") == (device == "mac")]
    if device != "mac":
        for scenario, count in (("deliveryMessage", 5), ("videoCall", 5), ("payBill", 5), ("unfamiliarScreen", 3)):
            expected.extend(f"{scenario}-{n + 1}" for n in range(count))
    check(len(set(expected)) == len(expected) >= (6 if device == "mac" else 61), "Incomplete audit plan")
    return sorted(expected)


def audit_passed(log, device):
    expected = checkpoints(device)
    check(not re.search(r"^AUDIT \[", log, re.M), f"Unresolved finding on {device}")
    receipts = re.findall(r"^AEGIS_AUDIT_OK \[([\w-]+)\] areas=([1-9]\d*)\s*$", log, re.M)
    actual = sorted(name for name, _ in receipts)
    check(actual == expected and log.count("AEGIS_AUDIT_OK [") == len(expected),
          f"{device} incomplete audit evidence. Missing {sorted(set(expected)-set(actual))}")
    sweeps = re.findall(r"^AUDITED \[([\w-]+)\] area ([1-9]\d*): ([1-9]\d*) positions\s*$", log, re.M)
    check(len(sweeps) == log.count("AUDITED [") == sum(int(n) for _, n in receipts),
          f"{device} incomplete scroll evidence")
    for name, count in receipts:
        areas = sorted(int(i) for screen, i, _ in sweeps if screen == name)
        check(areas == list(range(1, int(count) + 1)), f"{device} missing or repeated area on {name}")
    check(all(int(positions) <= 40 for _, _, positions in sweeps), f"{device} scroll limit reached")
    readings = re.findall(r"^AEGIS_OFFSET \[([\w-]+) (\d+)\] (\d+)/(\d+) height=(\d+)\s*$", log, re.M)
    check(len(readings) == log.count("AEGIS_OFFSET [") == sum(int(n) for _, _, n in sweeps),
          f"{device} missing or extra scroll geometry")
    by_area = {}
    for screen, index, y, end, height in readings:
        by_area.setdefault((screen, int(index)), []).append((int(y), int(end), int(height)))
    for screen, area, count in sweeps:
        samples = by_area.get((screen, int(area) - 1), [])
        check(len(samples) == int(count), f"{device} wrong sample count on {screen}")
        first_end = samples[0][1]
        check(all(abs(end - first_end) <= 2 for _, end, _ in samples),
              f"{device} changing scroll range on {screen}")
        check(samples[0][0] <= 2 and abs(first_end - samples[-1][0]) <= 2 and
              samples[-1][1] - samples[-1][0] <= 2,
              f"{device} scroll extremes not covered on {screen}")
        for i, (y, end, height) in enumerate(samples):
            check(height > 80 and y <= end, f"{device} invalid geometry on {screen}")
            if i:
                previous = samples[i-1]
                check(2 < y - previous[0] <= 0.85 * min(height, previous[2]),
                      f"{device} stalled or non-overlapping positions on {screen}")


def check_phone_results(log):
    """Validate a standalone iPhone message audit."""
    check_mobile_batches(log, "iphone", results_only=True)


def check_mobile_batches(log, device, *, results_only=False):
    results = {"check-strong", "dark-protection", "message-cues", "no-cues", "largest-protection"}
    pages = results if results_only else set(checkpoints(device))
    starts = re.findall(r"^AEGIS_AUDIT_START \[([\w-]+) ([\w-]+)\]$", log, re.M)
    check(len(starts) == log.count("AEGIS_AUDIT_START [") and {p for p, _ in starts} == pages,
          f"Missing or unexpected {device} audit starts")
    if not results_only:
        layouts = re.findall(r"^AEGIS_LAYOUT \[([\w-]+) ([\w-]+)\]$", log, re.M)
        check(layouts == starts and len(layouts) == log.count("AEGIS_LAYOUT ["),
              f"Missing stable {device} layout evidence")
    def proofs(page, prefix):
        """Extra stops that show a text which was reported while hidden."""
        found = [s for p, s in starts if p == page and re.fullmatch(prefix + r"proof-\d+", s)]
        check(found == [f"{prefix}proof-{i + 1}" for i in range(len(found))] and len(found) <= 20,
              f"Wrong {device} proof stops on {page}")
        return found

    expected = []
    for page in pages:
        counts = re.findall(fr"^AUDITED \[{page}\] area (\d+): ([1-9]\d*) positions$", log, re.M)
        check(len(counts) in ((1,) if page in results else (1, 2)), f"Missing {device} sweep for {page}")
        stops = ["opened"]
        for index, (area, count) in enumerate(counts):
            check(int(area) == index + 1 and int(count) <= 40, f"Wrong {device} sweep on {page}")
            if (page, f"{index}-top") in starts:
                stops.append(f"{index}-top")
            stops.extend(f"{index}-{i}" for i in range(1, int(count)))
        stops.extend(proofs(page, ""))
        if page == "protection":
            stops.extend(["reviewed", *proofs(page, "reviewed-")])
        if page in ("check-strong", "dark-protection"):
            stops.extend(["selected", *proofs(page, "selected-")])
            if device == "iphone":
                for stop in ("opened", "selected"):
                    check(log.count(f"AEGIS_CUE_HEADING [{page} {stop}]") == 1,
                          f"Missing warning heading on {page} {stop}")
        check([s for p, s in starts if p == page] == stops, f"Missing {device} position on {page}")
    # The screen itself must show readable words at every audited stop.
    pixels = re.findall(r"^AEGIS_PIXELS \[([\w-]+) ([\w-]+)\] words=(\d+) failures=0 weakest=(none|[\d.]+)$", log, re.M)
    check([(p, s) for p, s, _, _ in pixels] == starts and len(pixels) == log.count("AEGIS_PIXELS ["),
          f"Missing or failed {device} pixel contrast")
    for page, stop, words, weakest in pixels:
        check((weakest == "none") if words == "0" else (weakest != "none" and float(weakest) >= 4.5),
              f"Weak {device} pixel contrast on {page} {stop}")
    check({p for p, _, words, _ in pixels if int(words)} == pages, f"A {device} page was never measured")
    for page, stop in starts:
        for phase in ("contrast", "remaining", "dynamicType"):
            key = f"{page} {stop} {phase}"
            expected.extend([("BEGIN", key), ("END", key)])
    events = re.findall(r"^AEGIS_AX_(BEGIN|END|TIMEOUT) \[([^\]\n]+)\]", log, re.M)
    check(len(events) == log.count("AEGIS_AX_"), f"Malformed {device} AX evidence")
    # No interrupted request is accepted. A stalled one never recovers in place.
    check(events == expected, f"Incomplete or interrupted {device} audit batches")
    check_hidden(log, device, starts)
    edges = re.findall(r"^AEGIS_EDGE \[([\w-]+) ([\w-]+)\] moved=(-?\d+) limit=(\d+) end=(true|false)$", log, re.M)
    check(len(edges) == log.count("AEGIS_EDGE ["), f"Malformed {device} edge evidence")
    for page, stop, moved, limit, end in edges:
        # At the end of a page the audit may step back through blank space only.
        check((page, stop) in starts and int(limit) <= (60 if end == "true" else 24) and
              abs(int(moved)) <= int(limit) + 1 and (end == "false" or int(moved) > 0),
              f"The {device} audit left its position on {page} {stop}")


HIDDEN = re.compile(r"^AEGIS_(HIDDEN|SHOWN) \[([\w-]+) ([\w-]+)\] area=(\w+) page=(-?[\d.]+) x=(-?[\d.]+) height=([\d.]+) "
                    r"frame=(-?[\d.]+):(-?[\d.]+) view=(-?[\d.]+):(-?[\d.]+) label='(.*)'$", re.M)


def check_hidden(log, device, starts):
    """A contrast finding on hidden text is a debt. Recheck its size and its payment."""
    rows = HIDDEN.findall(log.replace("\r\n", "\n"))
    check(len(rows) == log.count("AEGIS_HIDDEN [") + log.count("AEGIS_SHOWN ["), f"Malformed {device} hidden text evidence")
    def visit(stop):
        """Sweep, selected and reviewed stops keep separate accounts."""
        head = stop.split("-")[0]
        return head if head in ("selected", "reviewed") else "sweep"
    entries = []
    for kind, page, stop, area, *numbers, label in rows:
        place, x, height, top, bottom, upper, lower = map(float, numbers)
        check((page, stop) in starts, f"Hidden text at an unknown {device} stop on {page}")
        check(abs(bottom - top - height) <= 0.3 and lower > upper, f"Invalid hidden text frame on {device} {page}")
        whole = top >= upper - 0.1 and bottom <= lower + 0.1
        if kind == "HIDDEN":
            check(not whole and (top < upper - 0.9 or bottom > lower + 0.9) and height <= lower - upper,
                  f"A visible text was postponed on {device} {page} {stop}")
        else:
            check(whole, f"A hidden text was accepted as shown on {device} {page} {stop}")
        entries.append((kind, page, stop, area, place, x, height, label))
    def same(a, b):
        return (a[1], visit(a[2]), a[3], a[7]) == (b[1], visit(b[2]), b[3], b[7]) and \
            all(abs(m - n) <= 3.1 for m, n in zip(a[4:7], b[4:7]))
    hidden = [e for e in entries if e[0] == "HIDDEN"]
    shown = [e for e in entries if e[0] == "SHOWN"]
    for text in hidden:
        paid = [e for e in shown if same(text, e)]
        check(len(paid) == 1, f"{device} {text[1]} never showed {text[7]!r} as a whole")
        check(not any(same(paid[0], e) and e[2] == paid[0][2] for e in hidden),
              f"{device} {text[1]} used the reported stop as its own proof")
    check(all(any(same(e, text) for text in hidden) for e in shown), f"Unexplained {device} proof")


def manifest(folder):
    return {p.relative_to(folder).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(folder.rglob("*")) if p.is_file() and p != folder / "record.json"}


def save(folder, results, **extra):
    data = dict(schema=1, commit=git("rev-parse", "HEAD"),
                clean=not git("status", "--porcelain", "--untracked-files=all"),
                gates=results, files=manifest(folder), **extra)
    (folder / "record.json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf8")


def check_protection(path, reference=ROOT / "docs/results/protection.json"):
    import math
    def load(file):
        data = json.loads(file.read_text(encoding="utf8"))
        elapsed = data.pop("microsecondsPerMessage")
        check(math.isfinite(elapsed) and elapsed > 0, "Invalid timing")
        check(data["thresholds"] == {"noSignsFound": 0, "worthChecking": 1, "strongSigns": 3,
                                     "manyStrongSigns": 6}, "Unexpected protection thresholds")
        sizes = [sum(g["messages"] for g in c["labels"].values()) for c in data["corpora"]]
        check(sizes == [5574, 2986, 2985], "Missing reference messages")
        audit = data["splitAudit"]
        remaining = sum(g["messages"] for g in audit["heldOutWithoutTuningMatches"]["labels"].values())
        check(remaining + sum(audit["heldOutMatchingTuning"].values()) == sizes[2], "Invalid overlap")
        return data
    check(load(path) == load(reference), "Protection replay differs from reference")


def check_appearance(trace, device):
    check("AEGIS_SIMULATOR_ERROR" not in trace and
          re.findall(r"^AEGIS_APPEARANCE_READY (\w+)$", trace, re.M) == ["dark"] and
          re.findall(r"^Dark XCTest exit=(-?\d+)$", trace, re.M) == ["0"] and
          re.findall(r"^AEGIS_APPEARANCE_RESTORED (\w+)$", trace, re.M) in (["light"], ["dark"]) and
          trace.index("AEGIS_APPEARANCE_READY") < trace.index("Dark XCTest exit=") <
          trace.index("AEGIS_APPEARANCE_RESTORED"), f"Incomplete {device} simulator appearance evidence")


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
        check(read("protection.log").strip() == "Protection fixture passed", "Incomplete protection fixture")
        if record.get("corpora"):
            check_protection(folder / "protection.json")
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
        segmented = any("AEGIS_SEGMENT [" in read(device + ".log") for device in DEVICES)
        if segmented or "segments" in record or (folder / "segments").exists():
            from apple_collect import verify_parts
            from apple_plan import ALL, parts
            check(segmented and record.get("segments") == list(parts(ALL, [])), "Incomplete segmented Apple record")
            verify_parts(folder, parts(ALL, []), commit, record["run"], record["attempt"], "xcode-27")
        for device in DEVICES:
            ui_passed(read(device + ".log"), device)
            audit_passed(read(device + ".log"), device)
            if device != "mac":
                check_mobile_batches(read(device + ".log"), device)
            required = ["01-home", "06-finale", "14-summary", "33-check-link", "34-marked-words",
                        "35-recovery-steps", "36-someone-to-ask", "37-iphone-protection"]
            if device != "mac":
                log = read(device + ".log")
                check(log.count("AEGIS_APPEARANCE [dark]") == 1 and
                      log.count("AEGIS_APPEARANCE_DEVICE before=") == 1,
                      f"Missing isolated dark appearance on {device}")
                trace = folder / "segments" / ("focus-" + device) if segmented else folder
                check_appearance((trace / (device + "-appearance.log")).read_text(encoding="utf8"), device)
                for screen in ("check-strong", "dark-protection"):
                    check(log.count(f"AEGIS_AUDIT_START [{screen} selected]") == 1 and
                          log.count(f"AEGIS_PASSAGE [{screen} selected]") == 1,
                          f"Missing selected-message contrast audit on {device} {screen}")
                required.extend(["24-dark-home", "25-dark-message", "32-no-cues",
                                 "38-largest-protection", "39-dark-protection", "40-marked-message",
                                 "41-unselected-message", "42-dark-marked", "43-reviewed-guide", "44-largest-guide"])
            for shot in required:
                pics = list((folder / device).glob(shot + "*.jpg"))
                check(pics and all(p.read_bytes()[:3] == b"\xff\xd8\xff" for p in pics), f"Missing {device} {shot}")
    return record
