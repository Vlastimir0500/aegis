"""Run AEGIS portable checks. Windows can use installed Swift or a WSL distribution."""
import argparse
import os
import platform
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from evidence import ROOT, PORTABLE, save, swift_count, git, check

OUT = ROOT / "build/portable"
FLAGS = ["-Xswiftc", "-strict-concurrency=complete", "-Xswiftc", "-warnings-as-errors"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--static-only", action="store_true", help="explicitly omit Swift and simulation, never release evidence")
    parser.add_argument("--swiftpm", action="store_true", help="Use SwiftPM on Windows instead of the x64 swiftc runner")
    args = parser.parse_args()
    os.chdir(ROOT)
    start = git("rev-parse", "HEAD")
    dirty = bool(git("status", "--porcelain"))
    if os.name == "nt" and not args.static_only and not shutil.which("swift") and shutil.which("wsl"):
        probe = subprocess.run(["wsl", "--", "bash", "tools/linux.sh", "swift", "--version"], capture_output=True)
        if probe.returncode == 0:
            return subprocess.call(["wsl", "--", "bash", "tools/linux.sh"])
        print("WSL unavailable:", probe.stdout.replace(b'\x00', b'').decode(errors="replace")[:250])
    OUT.mkdir(exist_ok=True, parents=True)
    for name in ("record.json", "benchmark.json", "versions.txt", *(g + ".log" for g in PORTABLE)):
        (OUT / name).unlink(missing_ok=True)
    results = {}

    def run(name, cmd, verify=None):
        print(f"Checking {name} ...", flush=True)
        log = OUT / (name + ".log")
        with log.open("wb") as f:
            result = subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT)
        output = log.read_text(encoding="utf8", errors="replace")
        if not result.returncode and verify:
            verify(output)
        if result.returncode:
            print(output[-3500:], flush=True)
            results[name] = "failed"
        else:
            if not output.strip():
                log.write_text("Completed with exit status 0\n", encoding="utf8")
            results[name] = "passed"
            if name == "swift-tests":
                print(f"{swift_count(output)} Swift tests passed.")
        return not result.returncode

    py = sys.executable
    run("structure", [py, "tools/structure.py"])
    run("contrast", [py, "tools/contrast.py"])
    run("tooling", [py, "-m", "unittest", "discover", "-s", "tools", "-p", "test_*.py", "-v"])
    if not args.static_only:
        if not shutil.which("swift"):
            print("No Swift available. Install Swift 6 or enable WSL. Static checks are diagnostic only.")
            return 2
        version = subprocess.check_output(["swift", "--version"], text=True)
        (OUT / "versions.txt").write_text(platform.platform() + "\n" + version, encoding="utf8")
        print(version.strip())
        swift = sorted(Path("AEGIS/App").glob("*.swift")) + sorted(Path("AEGISUITests").glob("*.swift"))
        run("parse", [py, "tools/parse_apple.py", *swift])
        with tempfile.TemporaryDirectory(prefix="aegis-") as scratch:
            if os.name == "nt" and not args.swiftpm:
                run("swift-tests", [py, "tools/windows_swift.py", "test", scratch], swift_count)
                built = run("release", [py, "tools/windows_swift.py", "release", scratch])
                bench = Path(scratch) / "aegis-bench.exe"
            else:
                options = ["--scratch-path", scratch]
                run("swift-tests", ["swift", "test", *options, *FLAGS], swift_count)
                built = run("release", ["swift", "build", "-c", "release", *options, *FLAGS])
                if built:
                    path = subprocess.check_output(["swift", "build", "-c", "release", *options, "--show-bin-path"], text=True).strip()
                    bench = Path(path) / ("aegis-bench.exe" if os.name == "nt" else "aegis-bench")
            if built:
                run("planner", [bench, "planner"])
                if run("benchmark", [bench, OUT / "benchmark.json"]):
                    run("replay", [py, "tools/check_benchmark.py", OUT / "benchmark.json",
                                   "--reference", "docs/results/benchmark.json"])
    check(git("rev-parse", "HEAD") == start, "Revision changed while checks were running")
    save(OUT, results, started_dirty=dirty)
    print(results)
    if args.static_only:
        print("STATIC ONLY. No Swift or native gates counted.")
        return int("failed" in results.values())
    return int(results != dict.fromkeys(PORTABLE, "passed"))


if __name__ == "__main__":
    sys.exit(main())
