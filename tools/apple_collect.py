"""Assemble native evidence without treating filtered tests or partial attempts as a pass."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import sys

from apple_plan import ALL, inputs
from evidence import DEVICES, NATIVE, ROOT, audit_passed, check, manifest, save, swift_count, ui_passed, validate


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_json(path):
    return json.loads(path.read_bytes())


def index_photos(sources, out, sha, run, attempt):
    """A hash inventory binds the screenshot job to the same captures as qualification."""
    images = {}
    for key, source in sources.items():
        if key == "engine":
            continue
        for path in sorted((source / key.split("-")[-1]).glob("*.jpg")):
            rel = path.relative_to(source).as_posix()
            check(rel not in images, f"Duplicate capture {rel}")
            target = out / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
            data = target.read_bytes()
            check(len(data) > 256 and data.startswith(b"\xff\xd8\xff") and data.endswith(b"\xff\xd9"),
                  f"Invalid or truncated screenshot {rel}")
            images[rel] = dict(segment=key, sha256=digest(target))
    index = out / "captures.json"
    index.write_bytes(json.dumps(dict(commit=sha, run=run, attempt=attempt, images=images),
                                 indent=2, sort_keys=True).encode())
    print(f"{len(images)} captures indexed for {sha}")
    return digest(index)


def require_gallery(out):
    # Derive ordinary stills from the source. The phone sequence emits four
    # practice views and three interludes from two interpolated names.
    source = (ROOT / "AEGISUITests/AEGISUITests.swift").read_text(encoding="utf8")
    for device in DEVICES:
        other = "iOS" if device == "mac" else "macOS"
        family = re.sub(r"#if os\(" + other + r"\).*?#endif", "", source, flags=re.S)
        shots = set(re.findall(r'\bphoto\("(\d\d-[\w-]+)"', family))
        shots.update(f"04-phone-{n}" for n in range(1, 5))
        shots.update(f"05-between-{n}" for n in range(1, 4))
        present = {p.stem for p in (out / device).glob("*.jpg")}
        missing = shots - present
        check(not missing, f"{device} missing named screenshots {sorted(missing)}")


def merged(out, jobs, gate):
    """Keep every raw summary. Prefix each batch only with its origin."""
    sections = []
    for key in jobs:
        path = out / "segments" / key / (gate + ".log")
        if path.is_file():
            sections.extend([f"AEGIS_SEGMENT [{key}]\n".encode(), path.read_bytes(), b"\n"])
    return b"".join(sections)


def collect(sources, out, jobs):
    for key, source in sources.items():
        # Images live once per output. Keep original records and raw logs even
        # when XCTest aborted before the record could be written.
        shutil.copytree(source, out / "segments" / key, ignore=shutil.ignore_patterns("*.jpg"))
    for gate in NATIVE:
        combined = merged(out, jobs, gate)
        if combined:
            (out / (gate + ".log")).write_bytes(combined)
    versions = next((d / "versions.txt" for d in sources.values() if (d / "versions.txt").exists()), None)
    if versions:
        shutil.copyfile(versions, out / "versions.txt")


def verify_parts(out, jobs, sha, run, attempt, runner):
    """Run at assembly and again when validating the extracted archive for release."""
    check(all(re.fullmatch(r"[1-9]\d*", x) for x in (run, attempt)), "Invalid workflow origin")
    check({d.name for d in (out / "segments").iterdir()} == set(jobs), "Incomplete or unexpected job set")
    versions = (out / "versions.txt").read_text(encoding="utf8").splitlines()
    if runner == "xcode-27":
        check(versions[0] == "Xcode 27.2", "Expected Xcode 27.2")
    seen = set()
    devices = {}
    images = {}
    for key, methods in jobs.items():
        part = out / "segments" / key
        d = key.split("-")[-1]
        rec = read_json(part / "record.json")
        check(rec["schema"] == 1 and rec["clean"] is True and rec["started_dirty"] is False,
              f"{key} dirty job")
        check((rec["commit"], rec["run"], rec["attempt"], rec["runner"], rec["segment"]) ==
              (sha, run, attempt, runner, key), f"{key} wrong revision, attempt, runner or job")
        check(rec["platforms"] == [d] and rec["tests"] == methods, f"{key} wrong scope")
        check(re.fullmatch(r"[1-9]\d*", rec["check_run"]) and rec["check_run"] not in seen,
              f"{key} invalid or repeated check run")
        seen.add(rec["check_run"])
        ios = d in ("iphone", "ipad")
        gates = [d, "ios-build"] if ios else [d]
        check(rec["gates"] == dict.fromkeys(gates, "passed"), f"{key} incomplete or failed gates")
        original = manifest(part)
        for rel in rec["files"]:
            if rel.startswith(d + "/") and rel.endswith(".jpg"):
                check(Path(rel).name == rel[len(d)+1:] and rel not in images, f"Unexpected image {rel}")
                original[rel] = digest(out / rel)
                images[rel] = dict(segment=key, sha256=original[rel])
        check(original == rec["files"], f"{key} modified files")
        check((part / "versions.txt").read_text(encoding="utf8").splitlines()[:5] == versions[:5],
              f"{key} mixed Xcode or macOS builds")
        log = (part / (d + ".log")).read_text(encoding="utf8", errors="replace")
        if d == "engine":
            swift_count(log)
        else:
            ui_passed(log, d, methods)
        if ios:
            destination = read_json(part / "destinations.json")
            sdk = tuple(destination["sdk"])
            runtime = destination["runtime"]
            model = destination["devices"][d]["deviceTypeIdentifier"]
            if runner == "xcode-27":
                check(sdk == (27, 2) and runtime.endswith(".iOS-27-2"), f"{key} expected iOS 27.2")
            current = sdk, runtime, model
            check(model and devices.setdefault(d, current) == current, f"{key} mixed simulator models or OS")
            check("** TEST BUILD SUCCEEDED **" in (part / "ios-build.log").read_text(encoding="utf8", errors="replace"),
                  f"{key} missing simulator test build")
    for gate in NATIVE:
        original = merged(out, jobs, gate)
        if original:
            check((out / (gate + ".log")).read_bytes() == original, f"Changed combined {gate} log")
    actual = {file.relative_to(out).as_posix() for d in DEVICES for file in (out / d).glob("*.jpg")}
    check(actual == set(images) and read_json(out / "captures.json") ==
          dict(commit=sha, run=run, attempt=attempt, images=images), "Capture inventory mismatch")


def required_jobs(jobs, full):
    expected = {"plan"}
    if "engine" in jobs:
        expected.add("engine")
    if any(k.startswith("focus-") for k in jobs):
        expected.update(["regression", "screenshots"])
    if any(k.startswith("ui-") for k in jobs):
        expected.update(["interaction", "accessibility"])
    if full:
        expected.add("portable")
    return expected


def main(action):
    sha, platforms, tests, jobs, full = inputs()
    run, attempt = os.environ["GITHUB_RUN_ID"], os.environ["GITHUB_RUN_ATTEMPT"]
    prefix = f"native-{sha}-{attempt}-"
    root = ROOT / "build/parts"
    sources = {key: root / (prefix + key) for key in jobs if (root / (prefix + key)).is_dir()}
    out = ROOT / ("build/screenshots" if action == "screenshots" else "out")
    out.mkdir(parents=True, exist_ok=False)
    if action == "qualify":
        collect(sources, out, jobs)
    fingerprint = index_photos(sources, out, sha, run, attempt)
    if action == "screenshots":
        # Preserve the available diagnostics even if some jobs never finished.
        if full and set(jobs) - {"engine"} <= set(sources) and all(
                (directory / "record.json").exists() and
                set(read_json(directory / "record.json")["gates"].values()) == {"passed"}
                for key, directory in sources.items() if key != "engine"):
            require_gallery(out)
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf8") as output:
            print("digest=" + fingerprint, file=output)
        return
    required = required_jobs(jobs, full)
    results = json.loads(os.environ["JOB_RESULTS"])
    failed = [name for name in sorted(required) if results.get(name, {}).get("result") != "success"]
    check(not failed, f"Unfinished or failed jobs {failed}. Preserving diagnostics only.")
    if "screenshots" in required:
        check(fingerprint == os.environ["CAPTURE_DIGEST"], "Screenshot job disagrees with qualification")
    verify_parts(out, jobs, sha, run, attempt, os.environ["RUNNER_LABEL"])
    if not tests:
        for d in set(platforms) & set(DEVICES):
            audit_passed((out / (d + ".log")).read_text(encoding="utf8", errors="replace"), d)
    if not full:
        print("Filtered or alternate runner diagnostics. No release record.")
        return
    require_gallery(out)
    validate(ROOT / "build/portable", sha, "portable")
    save(out, dict.fromkeys(NATIVE, "passed"), tests=[], platforms=list(ALL), run=run,
         attempt=attempt, segments=list(jobs), started_dirty=False)
    try:
        validate(out, sha, "native")
    except Exception:
        (out / "record.json").rename(out / "rejected.json")
        raise
    print("Complete native record and Linux checks verified. Local release still requires corpus replay.")


if __name__ == "__main__":
    check(sys.argv[1] in ("screenshots", "qualify"), "Unknown collection step")
    main(sys.argv[1])
