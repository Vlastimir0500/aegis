"""Stall sampling tests with a simulated clock and no real processes."""
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest

from stalls import StallSampler, allowance, pending, processes

BEGIN = b"AEGIS_AX_BEGIN [check-strong 0-1 contrast]\n"
END = b"AEGIS_AX_END [check-strong 0-1 contrast] seconds=0.8\n"
LISTING = """  101  93.5 /Users/r/Library/Developer/CoreSimulator/Devices/U/data/Containers/Bundle/Application/A/AEGIS.app/AEGIS
  102 /Library/Developer/CoreSimulator/Volumes/iOS_1/iOS 27.2.simruntime/Contents/Resources/RuntimeRoot/usr/libexec/testmanagerd
  103 /usr/libexec/testmanagerd
  104 /Applications/Safari.app/Contents/MacOS/Safari
"""


class StallTests(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.out, self.now, self.commands = Path(folder.name), 0.0, []

        def run(command, **_):
            self.commands.append(command)
            return SimpleNamespace(stdout=LISTING)

        self.sampler = StallSampler(self.out / "iphone.log", self.out, "iphone", limit=2,
                                    clock=lambda: self.now, run=run)

    def at(self, seconds, data):
        self.now = seconds
        self.sampler.step(data)

    def test_finds_only_an_unanswered_request(self):
        self.assertEqual(pending(BEGIN), "check-strong 0-1 contrast")
        self.assertIsNone(pending(BEGIN + END))
        self.assertIsNone(pending(BEGIN + b"AEGIS_AX_TIMEOUT [check-strong 0-1 contrast] code=-56\n"))
        self.assertIsNone(pending(b"noise AEGIS_AX_BEGIN [x contrast]\n"))
        self.assertLess(allowance("check-strong 0-1 contrast"), 15)
        self.assertGreater(allowance("home 0-1 dynamicType"), 10.2)

    def test_never_samples_host_services(self):
        self.assertEqual(processes(LISTING), [(101, "AEGIS"), (102, "testmanagerd")])

    def test_samples_a_stall_once_and_an_ordinary_request_never(self):
        self.at(0, BEGIN)
        self.at(5, BEGIN)
        self.at(5.5, BEGIN + END)
        self.assertEqual(self.commands, [])
        stalled = BEGIN + END + BEGIN.replace(b"0-1", b"0-2")
        for moment in (6, 11, 13, 14, 15):
            self.at(moment, stalled)
        self.assertEqual([c[3] for c in self.commands if c[0] == "sudo"], ["101", "102"])
        self.assertIn("AEGIS_STALL [check-strong 0-2 contrast]", (self.out / "iphone-stall-1.txt").read_text())

    def test_sampling_is_bounded_and_its_failure_is_recorded(self):
        def broken(*_, **__):
            raise OSError("sample missing")
        self.sampler.run = broken
        for n in range(4):
            data = BEGIN.replace(b"0-1", b"0-%d" % n)
            self.at(n * 20, data)
            self.at(n * 20 + 10, data)
        reports = sorted(self.out.glob("*-stall-*.txt"))
        self.assertEqual(len(reports), 2)
        self.assertIn("Sampling unavailable: sample missing", reports[0].read_text())
