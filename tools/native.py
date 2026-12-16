"""Run native checks with one simulator build and preserve the evidence even on failure."""
import json
import os
import platform
import re
from pathlib import Path
import subprocess
import sys
import tempfile
import time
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


def boot(udid, log):
    # Wait for the simulator OS, so XCTest's launch timeout measures the app.
    with log.open("wb") as f:
        try:
            command = ["xcrun", "simctl", "bootstatus", udid, "-b"]
            code = subprocess.call(command, stdout=f, stderr=subprocess.STDOUT, timeout=240)
        except subprocess.TimeoutExpired as exc:
            raise ValueError("Simulator failed to boot in 240 seconds") from exc
    check(code == 0, "Simulator failed to boot. See boot.log")


DARK_TEST = "testDarkAppearance"


def ui_batches(device, tests, udid, stream, appearance_log, invoke):
    """Reuse the simulator build. Test the actual OS appearance in a fresh XCTest invocation."""
    if device == "mac" or (tests and DARK_TEST not in tests):
        return invoke(tests, False)

    normal = [name for name in (tests or names(device)) if name != DARK_TEST]
    command = ["xcrun", "simctl", "ui", udid, "appearance"]
    with appearance_log.open("w", encoding="utf8") as trace:
        def readback():
            value = subprocess.check_output(command, text=True, timeout=30, stderr=trace).strip().lower()
            print("Read", repr(value), file=trace, flush=True)
            check(value in ("dark", "light"), "Unexpected simulator appearance. See appearance log.")
            return value

        def change(value):
            print("Set", value, file=trace, flush=True)
            subprocess.run([*command, value], check=True, timeout=30, stdout=trace, stderr=trace)
            for trial in range(5):
                if readback() == value:
                    return
                if trial < 4:
                    time.sleep(0.25)
            raise ValueError(f"Simulator did not switch to {value}. See appearance log.")

        previous = readback()
        try:
            status = 0
            if normal:
                if previous != "light":
                    change("light")
                stream.write(b"AEGIS_APPEARANCE [normal]\n")
                stream.flush()
                status = invoke(normal, False)
            change("dark")
            stream.write(b"\nAEGIS_APPEARANCE [dark]\n" if normal else b"AEGIS_APPEARANCE [dark]\n")
            stream.flush()
            dark_status = invoke([DARK_TEST], True)
            return status or dark_status
        finally:
            change(previous)


def run(platforms, tests, *, segment=None):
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
    if segment:
        check(not dirty, "Modified native job checkout")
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
    if segment:
        (build / "active-result").write_text(str(result), encoding="utf8")
    project = ["xcodebuild", "-project", "AEGIS.xcodeproj", "-scheme", "AEGIS", "-derivedDataPath", "build/derived"]
    results = {}
    origin = {}
    if segment:
        origin = dict(segment=segment, run=os.environ["GITHUB_RUN_ID"], attempt=os.environ["GITHUB_RUN_ATTEMPT"],
                      check_run=os.environ["CHECK_RUN_ID"], runner=os.environ["RUNNER_LABEL"])
    def read(*command):
        return subprocess.check_output(command, text=True).strip()
    def gate(name, command, verify=None):
        log = out / (name + ".log")
        print("Running", name, flush=True)
        results[name] = "failed"
        with log.open("wb") as f:
            code = command(f) if callable(command) else subprocess.call(command, stdout=f, stderr=subprocess.STDOUT)
        text = log.read_text(encoding="utf8", errors="replace")
        matched = [s[:500] for s in text.splitlines() if re.search(r"error:|warning:|^AUDIT \[|Test Case .*failed|Executed |Test run with |\*\* .* (SUCCEEDED|FAILED)", s)]
        print("\n".join((matched or text.splitlines())[-24:]), flush=True)
        if not code:
            try:
                if verify:
                    verify(text)
                results[name] = "passed"
            except ValueError as exc:
                print("Evidence error:", exc, flush=True)
        return results[name] == "passed"
    def suite(device, destination, action, signing, udid=None):
        def run_tests(stream):
            def invoke(methods, dark):
                folder = result / "dark" if dark else result
                folder.mkdir(exist_ok=True)
                bundle = folder / (device + ".xcresult")
                only = ["-only-testing:AEGISUITests/AEGISUITests/" + test for test in methods]
                command = project + ["-destination", destination, "-parallel-testing-enabled", "NO",
                                     "-resultBundlePath", bundle, signing, *only, action]
                code = subprocess.call(command, stdout=stream, stderr=subprocess.STDOUT)
                if bundle.exists():
                    exported = subprocess.call([sys.executable, "tools/export_photos.py", device, str(folder)])
                    return code or exported
                return code
            return ui_batches(device, tests, udid, stream, out / (device + "-appearance.log"), invoke)

        def verify_suite(log):
            ui_passed(log, device, tests)
            if not tests:
                audit_passed(log, device)
        gate(device, run_tests, verify_suite)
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
        if segment and os.environ["RUNNER_LABEL"] == "xcode-27":
            check(version.splitlines()[0] == "Xcode 27.2", "Unexpected Apple toolchain, expected Xcode 27.2")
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
                        if chosen[d]["state"] == "Shutdown":
                            boot(chosen[d]["udid"], out / (d + "-boot.log"))
                        suite(d, ids[d], "test-without-building", "CODE_SIGNING_ALLOWED=NO", chosen[d]["udid"])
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
        save(out, results, tests=tests, platforms=platforms, started_dirty=dirty, **origin)
    required = set(platforms) | ({"ios-build"} if ios else set())
    check(results == dict.fromkeys(required, "passed"), f"Native results {results}")
    if not tests and required == set(NATIVE) and version.startswith("Xcode 27"):
        validate(out, git("rev-parse", "HEAD"), "native")
    else:
        print("Diagnostic run only. Release requires every gate on Xcode 27.")


if __name__ == "__main__":
    if sys.argv[1] == "--segment":
        from apple_plan import inputs
        segment = os.environ["SEGMENT"]
        plan = inputs()[3]
        check(segment in plan, "Segment is outside the selected scope")
        run([segment.split("-")[-1]], plan[segment], segment=segment)
    elif sys.argv[1] == "--salvage":
        # A step deadline may arrive before xcodebuild closes its result.
        # Attempt attachment export once, never write a success receipt here.
        active = ROOT / "build/active-result"
        if active.exists() and not (ROOT / "out/record.json").exists():
            folder = Path(active.read_text(encoding="utf8"))
            for batch in (folder, folder / "dark"):
                for device in DEVICES:
                    if (batch / (device + ".xcresult")).exists() and not (batch / ("raw-" + device)).exists():
                        subprocess.run([sys.executable, "tools/export_photos.py", device, str(batch)], check=True)
    else:
        run(sys.argv[1].split(), sys.argv[2].split() if len(sys.argv) > 2 else [])
