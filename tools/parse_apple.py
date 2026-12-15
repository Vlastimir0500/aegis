"""Check syntax in both platform branches. No Apple frameworks are type-checked."""
import os
import subprocess
import sys

# Parsing requires no SDK. Do not pass a host SDK to a different target.
env = {k:v for k,v in os.environ.items() if k not in {"SDKROOT","SWIFTSDKROOT"}}
for target in ("arm64-apple-ios18.0", "arm64-apple-macosx15.0"):
    subprocess.run(["swiftc", "-frontend", "-parse", "-target", target, "-swift-version", "6",
                    "-warnings-as-errors", *sys.argv[1:]], check=True, env=env)
    print("Parsed", target, len(sys.argv) - 1, "files")
