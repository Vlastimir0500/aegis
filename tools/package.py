"""Require local replay and two consecutive GitHub full passes for this dev revision."""
import argparse
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile
from evidence import ROOT, check, git, validate
from verify_archive import verify

CODE = ("AEGIS.xcodeproj", "AEGIS", "AEGISUITests")
DOCS = ("docs/THIRD_PARTY_CREDITS.md", "docs/AI_USE.md")
LIMIT = 500_000_000


def build(portable, native, confirm=None):
    from qualification import verify_pair
    commit = git("rev-parse", "HEAD")
    check(not git("status", "--porcelain", "--untracked-files=all"), "Commit all changes first")
    records = []
    for kind, directory in (("portable", portable), ("native", native), ("native", confirm)):
        check(directory is not None and (directory / "record.json").is_file(), f"Missing {kind} record for {commit}")
        record = validate(directory, commit, kind)
        if kind == "portable":
            check(record.get("corpora") is True, "Run the local historical message replay before packaging")
        else:
            records.append(record)
    verify_pair(commit, records)
    files = git("ls-tree", "-r", "--name-only", commit, "--", *CODE, *DOCS).splitlines()
    for path in (*DOCS, "AEGIS.xcodeproj/project.pbxproj", "AEGIS.xcodeproj/xcshareddata/xcschemes/AEGIS.xcscheme",
                 "AEGIS/App/AEGISApp.swift", "AEGIS/App/iPhonePage.swift", "AEGIS/App/iPadPage.swift",
                 "AEGISUITests/AEGISUITests.swift"):
        check(path in files, f"Missing submission component {path}")
    target = ROOT / "AEGIS Submission.zip"
    with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
        staged = Path(tmp) / target.name
        subprocess.run(["git", "archive", "--format=zip", "--prefix=AEGIS/", f"--output={staged}",
                        commit, "--", *CODE, *DOCS], check=True, cwd=ROOT)
        with zipfile.ZipFile(staged) as z:
            check(z.testzip() is None, "Invalid ZIP")
            check(z.comment.decode("ascii") == commit, "Archive revision mismatch")
            check(sorted(n for n in z.namelist() if not n.endswith("/")) == sorted("AEGIS/" + p for p in files),
                  "Archive membership differs from verified files")
        check(staged.stat().st_size <= LIMIT, "Over the 500 MB limit")
        check(git("rev-parse", "HEAD") == commit and not git("status", "--porcelain"), "Checkout changed during packaging")
        digest = verify(staged, commit)
        check(git("rev-parse", "HEAD") == commit, "Revision changed during independent validation")
        staged.replace(target)
        print("Verified against committed Git blobs. SHA-256", digest)
    print(f"Technical archive {target} for {commit}. Eligibility must be assessed separately.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--portable", type=Path, default=ROOT / "build/portable")
    parser.add_argument("--native", type=Path, default=ROOT / "out")
    parser.add_argument("--confirm", type=Path, help="Second consecutive complete dev Apple run")
    args = parser.parse_args()
    (ROOT / "build").mkdir(exist_ok=True)
    try:
        build(args.portable, args.native, args.confirm)
    except (ValueError, KeyError, TypeError, OSError, zipfile.BadZipFile, subprocess.CalledProcessError) as err:
        sys.exit(f"Release blocked: {err}")
