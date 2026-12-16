"""Exercise archive membership, integrity and metadata without creating release evidence."""
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile
from verify_archive import verify


class ArchiveTests(unittest.TestCase):
    def test_exact_files_and_bytes(self):
        sha = "a" * 40
        filename = "AEGIS/AEGIS/App/Sample.swift"
        source = b"// fixture\n"
        digest = hashlib.sha1(b"blob %d\0" % len(source) + source).hexdigest()
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder) / "fixture.zip"
            for variant in ("valid", "old", "added", "missing", "altered", "directory"):
                with zipfile.ZipFile(p, "w") as z:
                    z.comment = b"old" if variant == "old" else sha.encode()
                    if variant != "missing":
                        z.writestr(filename, b"modified" if variant == "altered" else source)
                    if variant == "added":
                        z.writestr("AEGIS/unused", b"")
                    if variant == "directory":
                        z.writestr("other/", b"")
                with self.subTest(variant=variant), patch("verify_archive.tracked", return_value={filename: digest}):
                    if variant == "valid":
                        self.assertEqual(verify(p, sha), hashlib.sha256(p.read_bytes()).hexdigest())
                    else:
                        with self.assertRaises(ValueError):
                            verify(p, sha)
