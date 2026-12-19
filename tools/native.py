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
from stalls import StallSampler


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


def lifecycle(udid, log, action, timeout):
    command = ["xcrun", "simctl", action, udid]
    if action == "bootstatus":
        command.append("-b")  # Wait for data migration, SpringBoard and system services.
    with log.open("a", encoding="utf8") as trace:
        start = time.monotonic()
        print(*command, f"timeout={timeout}s", file=trace, flush=True)
        try:
            code = subprocess.call(command, stdin=subprocess.DEVNULL, stdout=trace,
                                   stderr=subprocess.STDOUT, timeout=timeout)
            detail = f"exit={code}"
        except (subprocess.TimeoutExpired, OSError) as exc:
            code, detail = -1, str(exc)
        message = f"{action} {detail} elapsed={time.monotonic() - start:.1f}s"
        print(message, file=trace, flush=True)
        if code:
            print("AEGIS_SIMULATOR_ERROR", message, file=trace)
            print("AEGIS_SIMULATOR_ERROR", message, flush=True)
        return code == 0


def boot(udid, log):
    check(lifecycle(udid, log, "bootstatus", 360), f"Simulator failed to boot. See {log.name}")


BUNDLE = "org.aegis.rehearsal"


def calm(trace, *, limit=480, clock=time.monotonic, sleep=time.sleep, load=os.getloadavg if hasattr(os, "getloadavg") else None):
    """Let the work that follows a first boot finish. This only waits and records."""
    start, most = clock(), 1.5 * (os.cpu_count() or 3)
    while True:
        busy, waited = load()[0], clock() - start
        if busy <= most or waited >= limit:
            state = "quiet" if busy <= most else "still busy"
            message = f"AEGIS_HOST {state} load={busy:.1f} limit={most:.1f} waited={waited:.0f}s"
            print(message, file=trace, flush=True)
            print(message, flush=True)
            return busy <= most
        sleep(10)


def settle(udid, log, app, *, limit=600, quick=10.0, clock=time.monotonic, sleep=time.sleep, load=None):
    """Wait until the simulator launches the app promptly, before any test starts.

    In 50452885108 bootstatus finished, but migration and indexing still kept the
    host busy. The first XCTest launch on iPhone and on iPad then timed out after
    three minutes. This installs and launches the same build outside XCTest, needs
    two prompt launches in a row, and removes the app again. A test is never repeated.
    """
    deadline = clock() + limit
    with log.open("a", encoding="utf8") as trace:
        def simctl(*args, timeout):
            start = clock()
            try:
                code = subprocess.call(["xcrun", "simctl", *args], stdin=subprocess.DEVNULL, stdout=trace,
                                       stderr=subprocess.STDOUT, timeout=timeout)
            except (subprocess.TimeoutExpired, OSError) as exc:
                code = str(exc)
            elapsed = clock() - start
            print(args[0], f"exit={code} elapsed={elapsed:.1f}s", file=trace, flush=True)
            return code == 0, elapsed

        installed, prompt = False, 0
        while clock() < deadline:
            installed = installed or simctl("install", udid, str(app), timeout=180)[0]
            if installed:
                started, elapsed = simctl("launch", udid, BUNDLE, "--ui-testing", timeout=120)
                simctl("terminate", udid, BUNDLE, timeout=60)
                prompt = prompt + 1 if started and elapsed <= quick else 0
                if prompt == 2:
                    removed, _ = simctl("uninstall", udid, BUNDLE, timeout=60)
                    check(removed, f"Could not remove the readiness copy. See {log.name}")
                    print("AEGIS_SIMULATOR_SETTLED", file=trace, flush=True)
                    calm(trace, clock=clock, sleep=sleep, load=load or os.getloadavg)
                    return
            sleep(5)
        print("AEGIS_SIMULATOR_ERROR did not settle", file=trace)
        print("AEGIS_SIMULATOR_ERROR did not settle", flush=True)
    raise ValueError(f"Simulator did not settle. See {log.name}")


DARK_TEST = "testDarkAppearance"


def simulator_ui(command, trace, deadline):
    """Bound idempotent CoreSimulator requests. Never retry XCTest."""
    for attempt in range(1, 4):
        start = time.monotonic()
        timeout = min(60, deadline - start)
        check(timeout > 0, "Simulator appearance readiness deadline expired")
        print(*command, f"attempt={attempt} timeout={timeout:.1f}s", file=trace, flush=True)
        # A child holding an inherited pipe must not block the parent waiting for EOF.
        with tempfile.TemporaryFile() as output, tempfile.TemporaryFile() as errors:
            try:
                result = subprocess.run(command, stdin=subprocess.DEVNULL, stdout=output,
                                        stderr=errors, timeout=timeout)
                code = result.returncode
            except subprocess.TimeoutExpired:
                code = None
            output.seek(0)
            errors.seek(0)
            value = output.read().decode("utf8", "replace").strip()
            detail = errors.read().decode("utf8", "replace").strip()
        status = "timeout" if code is None else f"exit={code}"
        print(f"{status} elapsed={time.monotonic() - start:.1f}s stdout={value!r} stderr={detail!r}",
              file=trace, flush=True)
        if code == 0:
            return value
        transient = code is None or re.search(
            r"timed out|temporarily unavailable|connection (?:interrupted|invalidated)|"
            r"service not ready|current state: booting", detail, re.I)
        delay = 2 ** (attempt - 1)
        if not transient or attempt == 3 or time.monotonic() + delay >= deadline:
            raise ValueError(f"simctl ui failed ({status}): {detail or value}")
        time.sleep(delay)


def ui_batches(device, tests, udid, stream, appearance_log, invoke, *, fresh=False):
    """Reuse the simulator build. Test the actual OS appearance in a fresh XCTest invocation."""
    if device == "mac" or (tests and DARK_TEST not in tests):
        return invoke(tests, False)

    normal = [name for name in (tests or names(device)) if name != DARK_TEST]
    command = ["xcrun", "simctl", "ui", udid, "appearance"]
    with appearance_log.open("w", encoding="utf8") as trace:
        def readback(deadline):
            value = simulator_ui(command, trace, deadline).strip().lower()
            check(value in ("dark", "light"), f"Unexpected simulator appearance: {value!r}")
            return value

        def change(value):
            deadline = time.monotonic() + 150
            simulator_ui([*command, value], trace, deadline)
            for trial in range(5):
                if readback(deadline) == value:
                    return
                if trial < 4:
                    time.sleep(0.25 * 2 ** trial)
            raise ValueError(f"Simulator did not switch to {value}. See appearance log.")

        def configure(operation, *args):
            try:
                return operation(*args)
            except (ValueError, OSError) as exc:
                print("AEGIS_SIMULATOR_ERROR", exc, file=trace, flush=True)
                print("AEGIS_SIMULATOR_ERROR", exc, flush=True)
                raise

        # Launch the ordinary suite first on a fresh hosted device. A cold simctl ui
        # service must never prevent unrelated XCTest results from being captured.
        previous = None
        try:
            status = 0
            if normal:
                if not fresh:
                    previous = configure(readback, time.monotonic() + 150)
                    if previous != "light":
                        configure(change, "light")
                stream.write(b"AEGIS_APPEARANCE [normal]\n")
                stream.flush()
                print("Starting ordinary XCTest", file=trace, flush=True)
                status = invoke(normal, False)
                print(f"Ordinary XCTest exit={status}", file=trace, flush=True)
            if previous is None:
                previous = configure(readback, time.monotonic() + 150)
            configure(change, "dark")
            print("AEGIS_APPEARANCE_READY dark", file=trace, flush=True)
            stream.write(b"\nAEGIS_APPEARANCE [dark]\n" if normal else b"AEGIS_APPEARANCE [dark]\n")
            stream.flush()
            dark_status = invoke([DARK_TEST], True)
            print(f"Dark XCTest exit={dark_status}", file=trace, flush=True)
            return status or dark_status
        finally:
            if previous is not None:
                configure(change, previous)
                print("AEGIS_APPEARANCE_RESTORED", previous, file=trace, flush=True)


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
        return subprocess.check_output(command, stdin=subprocess.DEVNULL, text=True, timeout=90).strip()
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
    def suite(device, destination, action, signing, udid=None, *, fresh=False):
        def run_tests(stream):
            def invoke(methods, dark):
                folder = result / "dark" if dark else result
                folder.mkdir(exist_ok=True)
                bundle = folder / (device + ".xcresult")
                only = ["-only-testing:AEGISUITests/AEGISUITests/" + test for test in methods]
                command = project + ["-destination", destination, "-parallel-testing-enabled", "NO",
                                     "-resultBundlePath", bundle,
                                     # 50437903792 spent ten minutes of the job on a failed system
                                     # report. The stall sampler records the processes instead.
                                     "-collect-test-diagnostics", "never", signing, *only, action]
                with StallSampler(out / (device + ".log"), out, device):
                    code = subprocess.call(command, stdout=stream, stderr=subprocess.STDOUT)
                if bundle.exists():
                    exported = subprocess.call([sys.executable, "tools/export_photos.py", device, str(folder)])
                    return code or exported
                return code
            return ui_batches(device, tests, udid, stream, out / (device + "-appearance.log"), invoke, fresh=fresh)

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
        if set(selected) & {"iphone", "ipad"} and os.getenv("GITHUB_ACTIONS") == "true":
            # Spotlight indexes the fresh build folder during the tests. A hosted
            # machine is discarded afterwards. Never change a person's own Mac.
            try:
                code = subprocess.call(["sudo", "-n", "mdutil", "-a", "-i", "off"], stdin=subprocess.DEVNULL,
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
            except (OSError, subprocess.TimeoutExpired) as exc:
                code = exc
            print("Spotlight indexing off, exit", code, flush=True)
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
                    udid, state = chosen[d]["udid"], chosen[d]["state"]
                    boot_log = out / (d + "-boot.log")
                    hosted = os.getenv("GITHUB_ACTIONS") == "true" or bool(os.getenv("CM_BUILD_ID"))
                    fresh = hosted and state == "Shutdown"
                    try:
                        if state in ("Shutdown", "Booting"):
                            boot(udid, boot_log)
                            settle(udid, boot_log, ROOT / "build/derived/Build/Products/Debug-iphonesimulator/AEGIS.app")
                        suite(d, ids[d], "test-without-building", "CODE_SIGNING_ALLOWED=NO", udid, fresh=fresh)
                    finally:
                        # Never shut down a pre-existing device. Avoid a second, unbounded
                        # discovery request and preserve any primary failure during cleanup.
                        if fresh and not lifecycle(udid, boot_log, "shutdown", 60):
                            results[d] = "failed"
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
