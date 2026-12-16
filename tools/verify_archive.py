"""Verify the technical ZIP against Git objects independently of the packager."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def tracked(commit):
    command = ["git", "ls-tree", "-r", "-z", commit, "--", "AEGIS", "AEGISUITests",
               "AEGIS.xcodeproj", "docs/THIRD_PARTY_CREDITS.md", "docs/AI_USE.md"]
    files = {}
    for entry in subprocess.check_output(command, cwd=ROOT).split(b"\0"):
        if not entry:
            continue
        fields, path = entry.split(b"\t", 1)
        mode, kind, digest = fields.split()
        if mode not in (b"100644", b"100755") or kind != b"blob":
            raise ValueError("Unexpected Git object in release")
        files["AEGIS/" + path.decode()] = digest.decode()
    if not files:
        raise ValueError("No release files")
    return files


def verify(path, commit):
    expected = tracked(commit)
    with zipfile.ZipFile(path) as z:
        if z.comment != commit.encode("ascii") or path.stat().st_size > 500_000_000:
            raise ValueError("Wrong archive revision or size")
        entries = z.infolist()
        if len(entries) != len(set(z.namelist())):
            raise ValueError("Repeated archive entry")
        allowed_dirs = {str(folder).replace("\\", "/") + "/" for name in expected
                        for folder in Path(name).parents if str(folder) != "."}
        for f in entries:
            if f.is_dir():
                if f.filename not in allowed_dirs or f.file_size:
                    raise ValueError("Unexpected directory")
                continue
            if f.filename not in expected or f.external_attr >> 28 == 10:
                raise ValueError("Unexpected file " + f.filename)
            data = z.read(f)
            digest = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
            if digest != expected.pop(f.filename):
                raise ValueError("Bytes differ from Git for " + f.filename)
        if expected:
            raise ValueError("Missing release files")
    return hashlib.sha256(path.read_bytes()).hexdigest()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    args = parser.parse_args()
    try:
        sha = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
        print("Content verified against", sha, "SHA-256", verify(args.archive, sha))
        print("This checks source bytes only. Native and portable qualification are separate.")
    except (OSError, ValueError, zipfile.BadZipFile, subprocess.CalledProcessError) as exc:
        sys.exit(str(exc))
