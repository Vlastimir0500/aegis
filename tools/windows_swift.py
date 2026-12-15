"""Build x64 Windows Swift tests and benchmarks directly when SwiftPM's build service is unavailable.

The Swift Testing entry point is the one used by the SwiftPM test runner in Swift 6.4.
The app's Xcode targets never compile this host-only adapter.
"""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from evidence import ROOT, check


def toolchain():
    compiler = shutil.which("swiftc")
    check(compiler, "Put the Windows Swift toolchain on PATH.")
    info = json.loads(subprocess.check_output([compiler, "-print-target-info"]))
    check(info["target"]["arch"] == "x86_64", "Use SwiftPM for other architectures.")
    match = re.search(r"Swift version (\d+\.\d+(?:\.\d+)?)", info["compilerVersion"])
    check(match, "Cannot determine Swift toolchain version")
    version = match[1]
    base = Path(compiler).parents[4]
    sdk = Path(os.environ.get("SDKROOT") or base / "Platforms" / version / "Windows.platform/Developer/SDKs/Windows.sdk")
    testing = sdk.parents[1] / "Library" / ("Testing-" + version) / "usr"
    check((testing / "bin64/Testing.dll").is_file(), f"Missing Swift Testing next to {sdk}")
    os.environ["PATH"] = str(testing / "bin64") + os.pathsep + os.environ["PATH"]
    return compiler, sdk, testing / "lib/swift/windows"


def build(kind, out):
    compiler, sdk, testing = toolchain()
    core = sorted((ROOT / "AEGIS/Core").glob("*.swift"))
    flags = [compiler, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
             "-Xlinker", "/WX", "-whole-module-optimization", "-sdk", sdk, "-module-cache-path", out / "cache"]
    test = kind == "test"
    flags += ["-enable-testing", "-Onone"] if test else ["-O"]
    subprocess.run([*flags, "-parse-as-library", "-module-name", "AEGISCore", "-emit-library", "-emit-module",
                    "-emit-module-path", out / "AEGISCore.swiftmodule", *core, "-o", out / "AEGISCore.dll"], check=True)
    flags += ["-I", out, "-L", out, "-lAEGISCore"]
    if test:
        runner = out / "Runner.swift"
        runner.write_text("import Testing\n@main struct AegisTestingMain {\n"
                          "    static func main() async { let _: Never = await Testing.__swiftPMEntryPoint() }\n}\n",
                          encoding="utf8")
        sources = sorted((ROOT / "Tests/AEGISCoreTests").glob("*.swift"))
        subprocess.run([*flags, "-parse-as-library", "-module-name", "AEGISCoreTests", "-I", testing, "-L",
                        testing / "x86_64", "-lTesting", *sources, runner, "-o", out / "Checks.exe"], check=True)
        subprocess.run([out / "Checks.exe"], check=True)
    else:
        sources = sorted((ROOT / "Benchmarks/aegis-bench").glob("*.swift"))
        subprocess.run([*flags, *sources, "-o", out / "aegis-bench.exe"], check=True)


if __name__ == "__main__":
    check(os.name == "nt" and sys.argv[1] in {"test", "release"}, "Expected Windows test or release")
    build(sys.argv[1], Path(sys.argv[2]))
