"""Check syntax in both platform branches. No Apple frameworks are type-checked."""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

# Parsing requires no SDK. Do not pass a host SDK to a different target.
env = {k:v for k,v in os.environ.items() if k not in {"SDKROOT","SWIFTSDKROOT"}}
for target in ("arm64-apple-ios18.0", "arm64-apple-macosx15.0"):
    subprocess.run(["swiftc", "-frontend", "-parse", "-target", target, "-swift-version", "6",
                    "-warnings-as-errors", *sys.argv[1:]], check=True, env=env)
    print("Parsed", target, len(sys.argv) - 1, "files")

# Build the same geometry decisions XCTest uses, without importing XCTest.
root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="aegis-geometry-") as folder:
    binary = Path(folder) / ("geometry.exe" if os.name == "nt" else "geometry")
    subprocess.run(["swiftc", "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
                    "-parse-as-library", root / "AEGISUITests/AuditGeometry.swift",
                    root / "AEGISUITests/PixelContrast.swift",
                    root / "tools/GeometryRegression.swift", "-o", binary], check=True)
    subprocess.run([binary], check=True)
