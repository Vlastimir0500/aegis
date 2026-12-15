"""Run native checks with one simulator build and preserve the evidence even on failure."""
import json
import os
import platform
import re
from pathlib import Path
import subprocess
import sys
import tempfile
from evidence import ROOT, DEVICES, NATIVE, check, names, git, save, swift_count, ui_passed, audit_passed, validate


def devices(payload, sdk, requested):
    available = []
    for runtime, values in payload["devices"].items():
        match = re.search(r"\.iOS-(\d+)-(\d+)", runtime)
        if not match:
            continue
        version = tuple(map(int, match.groups()))
        if not (18, 0) <= version <= sdk:
            continue
        choices = {}
        for kind, prefix, preferred in [("iphone", "iPhone ", "iPhone 17"), ("ipad", "iPad ", "iPad Air 11")]:
            models = [d for d in values if d.get("isAvailable", True) and d["name"].startswith(prefix)]
            if models:
                choices[kind] = min(models, key=lambda d: (d["name"] != preferred, not d["name"].startswith(preferred), d["name"]))
        if set(requested) <= choices.keys():
            available.append((version, runtime, choices))
    check(available, f"No available runtime for {requested} up to iOS SDK {sdk}")
    return max(available, key=lambda item: item[0])[1:]


def run(platforms, tests):
    os.chdir(ROOT)
    valid = {"engine", *DEVICES}
    check(platforms and set(platforms) <= valid and len(set(platforms)) == len(platforms), "Invalid platforms")
    selected = [d for d in DEVICES if d in platforms]
    check(len(set(tests)) == len(tests) and (not tests or selected), "Invalid test filter")
    for device in selected:
        check(set(tests) <= set(names(device)), f"Unknown test for {device}")
    check(platform.system() == "Darwin", "macOS with Xcode is required")
    expected = os.environ.get("EXPECTED_SHA") or os.environ.get("GITHUB_SHA") or os.environ.get("CM_COMMIT")
    start = git("rev-parse", "HEAD")
    dirty = bool(git("status", "--porcelain"))
    check(not expected or start == expected, "Unexpected revision")
    out = ROOT / "out"
    if out.exists() and any(out.iterdir()):
        # Never merge with an earlier run or discard existing evidence.
        build = ROOT / "build"
        build.mkdir(exist_ok=True)
        out.rename(Path(tempfile.mkdtemp(dir=build, prefix="previous-")) / "out")
    out.mkdir(exist_ok=True)
    build = ROOT / "build"
    build.mkdir(exist_ok=True)
    result = Path(tempfile.mkdtemp(prefix="results-", dir=build))
    project = ["xcodebuild", "-project", "AEGIS.xcodeproj", "-scheme", "AEGIS", "-derivedDataPath", "build/derived"]
    only = ["-only-testing:AEGISUITests/AEGISUITests/" + test for test in tests]
    results = {}
    def read(*command):
        return subprocess.check_output(command, text=True).strip()
    def gate(name, command, verify=None):
        log = out / (name + ".log")
        print("Running", name, flush=True)
        with log.open("wb") as f:
            code = subprocess.call(command, stdout=f, stderr=subprocess.STDOUT)
        text = log.read_text(encoding="utf8", errors="replace")
        matched = [s[:500] for s in text.splitlines() if re.search(r"error:|warning:|^AUDIT \[|Test Case .*failed|Executed |Test run with |\*\* .* (SUCCEEDED|FAILED)", s)]
        print("\n".join((matched or text.splitlines())[-24:]), flush=True)
        results[name] = "failed"
        if not code:
            try:
                if verify:
                    verify(text)
                results[name] = "passed"
            except ValueError as exc:
                print("Evidence error:", exc, flush=True)
        return results[name] == "passed"
    def suite(device, destination, action, signing):
        bundle = result / (device + ".xcresult")
        def verify_suite(log):
            ui_passed(log, device, tests)
            if not tests:
                audit_passed(log, device)
        gate(device, project + ["-destination", destination, "-parallel-testing-enabled", "NO",
                                "-resultBundlePath", bundle, signing, *only, action],
             verify_suite)
        if bundle.exists():
            if subprocess.call([sys.executable, "tools/export_photos.py", device, str(result)]):
                results[device] = "failed"
    try:
        preferred = Path("/Applications/Xcode_27.2.app/Contents/Developer")
        if preferred.is_dir() and not os.getenv("DEVELOPER_DIR"):
            os.environ["DEVELOPER_DIR"] = str(preferred)
        version = read("xcodebuild", "-version")
        versions = "\n".join([version, read("sw_vers"), read("swift", "--version"), read("xcode-select", "-p")])
        print(versions, flush=True)
        (out / "versions.txt").write_text(versions + "\n", encoding="utf8")
        if os.getenv("RUNNER_LABEL", "xcode-27") == "xcode-27":
            check(version.startswith("Xcode 27"), "Unexpected Apple toolchain")
        if "engine" in platforms:
            gate("engine", ["swift", "test", "-Xswiftc", "-strict-concurrency=complete", "-Xswiftc", "-warnings-as-errors"], swift_count)
        ios = [d for d in selected if d != "mac"]
        if "mac" in selected:
            suite("mac", "platform=macOS,arch=" + platform.machine(), "test", "CODE_SIGN_IDENTITY=-")
        if ios:
            sdk = tuple(map(int, read("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version").split(".")[:2]))
            runtime, chosen = devices(json.loads(read("xcrun", "simctl", "list", "devices", "available", "-j")), sdk, ios)
            destinations = json.dumps(dict(runtime=runtime, sdk=sdk, devices=chosen), indent=2)
            (out / "destinations.json").write_text(destinations, encoding="utf8")
            print(destinations)
            ids = {d: "id=" + chosen[d]["udid"] for d in ios}
            if gate("ios-build", project + ["-destination", ids[ios[0]], "CODE_SIGNING_ALLOWED=NO", "build-for-testing"]):
                for d in ios:
                    try:
                        suite(d, ids[d], "test-without-building", "CODE_SIGNING_ALLOWED=NO")
                    finally:
                        # Release an idle simulator on disposable CI hosts before the next family.
                        # Never shut down a developer's pre-existing device.
                        if (os.getenv("GITHUB_ACTIONS") == "true" or os.getenv("CM_BUILD_ID")) and chosen[d]["state"] == "Shutdown":
                            udid = chosen[d]["udid"]
                            current = json.loads(read("xcrun", "simctl", "list", "devices", "-j"))["devices"]
                            if any(x["udid"] == udid and x["state"] == "Booted" for x in current[runtime]):
                                subprocess.run(["xcrun", "simctl", "shutdown", udid], check=True)
    finally:
        check(git("rev-parse", "HEAD") == start, "Revision changed during verification")
        save(out, results, tests=tests, platforms=platforms, started_dirty=dirty)
    required = set(platforms) | ({"ios-build"} if ios else set())
    check(results == dict.fromkeys(required, "passed"), f"Native results {results}")
    if not tests and required == set(NATIVE) and version.startswith("Xcode 27"):
        validate(out, git("rev-parse", "HEAD"), "native")
    else:
        print("Diagnostic run only. Release requires every gate on Xcode 27.")


if __name__ == "__main__":
    run(sys.argv[1].split(), sys.argv[2].split() if len(sys.argv) > 2 else [])
