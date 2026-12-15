"""Saves the named screenshots from a UI test run as small JPEG files.

Usage (on a Mac): python3 tools/export_photos.py iphone
Reads build/results/iphone.xcresult and writes out/iphone/*.jpg.
"""
import json
import pathlib
import re
import subprocess
import sys


def named_capture(name):
    """Export deliberately named views and diagnostics, never automatic recordings."""
    return re.match(r"(\d\d-|audit-)", name) is not None


def main():
    device = sys.argv[1]
    results = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else pathlib.Path("build/results")
    bundle = results / f"{device}.xcresult"
    raw = results / f"raw-{device}"
    out = pathlib.Path(f"out/{device}")

    if not bundle.exists():
        sys.exit("no results to export")
    subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", bundle, "--output-path", raw],
                   check=True, stdout=subprocess.DEVNULL)
    out.mkdir(parents=True, exist_ok=True)
    count = 0
    for test in json.loads((raw / "manifest.json").read_text()):
        for a in test["attachments"]:
            name = a.get("suggestedHumanReadableName", "")
            if not named_capture(name):
                continue  # skips screen recordings and automatic screenshots
            short = re.sub(r"_\d+_[0-9A-Fa-f-]{36}.*", "", name)
            subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "75", "-Z", "1500",
                            raw / a["exportedFileName"], "--out", out / f"{short}.jpg"], check=True, stdout=subprocess.DEVNULL)
            count += 1
    print(f"exported {count} screenshots for {device}")


if __name__ == "__main__":
    main()
