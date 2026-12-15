"""Run AEGIS portable checks. Windows can use installed Swift or a WSL distribution."""
import argparse
import os
import platform
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from evidence import check_protection, ROOT, PORTABLE, save, swift_count, git, check

OUT = ROOT / "build/portable"
FLAGS = ["-Xswiftc", "-strict-concurrency=complete", "-Xswiftc", "-warnings-as-errors"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--static-only", action="store_true", help="explicitly omit Swift and simulation, never release evidence")
    parser.add_argument("--swiftpm", action="store_true", help="Use SwiftPM on Windows instead of the x64 swiftc runner")
    parser.add_argument("--corpora", type=Path, nargs=2, metavar=("UCI", "MISHRA"),
                        help="Also replay both historical datasets from local files, without downloading anything")
    args = parser.parse_args()
    if args.corpora:
        import hashlib
        if args.static_only:
            parser.error("--corpora needs Swift")
        args.corpora = [p.resolve() for p in args.corpora]
        for path, expected in zip(args.corpora, [
                "7d039a24a6083ed9ef0f806ebad56bbb976e3aeb8de05669173bfdc4996c239d",
                "649844f1c62a6b27e145eaf17a65f7010c56c390e11a794ea8329993a05ba71e"]):
            check(hashlib.sha256(path.read_bytes()).hexdigest() == expected, "Unexpected historical dataset")
    os.chdir(ROOT)
    start = git("rev-parse", "HEAD")
    dirty = bool(git("status", "--porcelain"))
    if os.name == "nt" and not args.static_only and not shutil.which("swift") and shutil.which("wsl") and not args.corpora:
        probe = subprocess.run(["wsl", "--", "bash", "tools/linux.sh", "swift", "--version"], capture_output=True)
        if probe.returncode == 0:
            return subprocess.call(["wsl", "--", "bash", "tools/linux.sh"])
        print("WSL unavailable:", probe.stdout.replace(b'\x00', b'').decode(errors="replace")[:250])
    OUT.mkdir(exist_ok=True, parents=True)
    for name in ("record.json", "benchmark.json", "protection.json", "corpora.log", "versions.txt", *(g + ".log" for g in PORTABLE)):
        (OUT / name).unlink(missing_ok=True)
    results = {}

    def run(name, cmd, verify=None):
        print(f"Checking {name} ...", flush=True)
        log = OUT / (name + ".log")
        with log.open("wb") as f:
            result = subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT)
        output = log.read_text(encoding="utf8", errors="replace")
        if not result.returncode and verify:
            try:
                verify(output)
            except (ValueError, KeyError, OSError, TypeError) as error:
                print(f"Evidence error for {name}: {error}", flush=True)
                results[name] = "failed"
                return False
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
    if shutil.which("node"):
        print("Checking browser examples ...", flush=True)
        if subprocess.call(["node", "tools/preview/test.js"]):
            results["tooling"] = "failed"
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
                run("protection", [bench, "protection-fixture"],
                    lambda text: check(text.strip() == "Protection fixture passed", "Incomplete protection fixture"))
                if args.corpora:
                    ok = run("corpora", [bench, "protection", *args.corpora, OUT / "protection.json"],
                             lambda _: check_protection(OUT / "protection.json"))
                    results.pop("corpora")
                    if not ok:
                        results["protection"] = "failed"
                run("planner", [bench, "planner"])
                if run("benchmark", [bench, OUT / "benchmark.json"]):
                    run("replay", [py, "tools/check_benchmark.py", OUT / "benchmark.json",
                                   "--reference", "docs/results/benchmark.json"])
    check(git("rev-parse", "HEAD") == start, "Revision changed while checks were running")
    save(OUT, results, started_dirty=dirty, corpora=bool(args.corpora))
    print(results)
    if args.static_only:
        print("STATIC ONLY. No Swift or native gates counted.")
        return int("failed" in results.values())
    return int(results != dict.fromkeys(PORTABLE, "passed"))


if __name__ == "__main__":
    sys.exit(main())
