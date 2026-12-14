"""Builds "AEGIS Submission.zip": the app project only, from the verified commit.

Refuses to run unless docs/results/verification.json records a pass for every
gate, and the app code has not changed since the verified commit.
Usage: python tools/package.py
"""
import json
import pathlib
import subprocess
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
CODE = ["AEGIS.xcodeproj", "AEGIS", "AEGISUITests"]
DOCS = ["docs/THIRD_PARTY_CREDITS.md", "docs/AI_USE.md"]
LIMIT = 500_000_000

git = lambda *a: subprocess.run(["git", *a], cwd=ROOT, check=True, capture_output=True, text=True).stdout.strip()
record = json.loads((ROOT / "docs/results/verification.json").read_text(encoding="utf-8"))
failed = [g["gate"] for g in record["gates"] if g["result"] != "Passed"]
if failed:
    sys.exit(f"not verified: {failed}")
if changed := git("diff", "--name-only", record["commit"], "--", *CODE):
    sys.exit(f"app code changed since it was verified:\n{changed}")

target = ROOT / "AEGIS Submission.zip"
git("archive", "--format=zip", "--prefix=AEGIS/", f"--output={target}", "HEAD", *CODE, *DOCS)
with zipfile.ZipFile(target) as z:
    assert z.testzip() is None
    names = z.namelist()
size = target.stat().st_size
assert size < LIMIT and "AEGIS/AEGIS.xcodeproj/project.pbxproj" in names
print(f"{target.name}: {size / 1e6:.2f} MB, {len(names)} entries")
