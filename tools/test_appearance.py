"""Simulator appearance control tests. No simulator state or release records are used."""
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import Mock, call, patch

import native


class AppearanceTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.log = Path(tmp.name) / "appearance.log"
        self.stream = BytesIO()
        self.invoke = Mock(return_value=0)
        self.read = patch("native.subprocess.check_output").start()
        self.change = patch("native.subprocess.run").start()
        self.addCleanup(patch.stopall)

    def run_batches(self, tests, device="iphone"):
        return native.ui_batches(device, tests, "sim", self.stream, self.log, self.invoke)

    def test_normal_failure_still_runs_dark_and_restores(self):
        self.read.side_effect = ["light\n", "dark\n", "light\n"]
        self.invoke.side_effect = [6, 0]
        self.assertEqual(self.run_batches([native.DARK_TEST, "testDrill"]), 6)
        self.assertEqual(self.invoke.call_args_list, [call(["testDrill"], False), call([native.DARK_TEST], True)])
        self.assertEqual(self.stream.getvalue().split(), [b"AEGIS_APPEARANCE", b"[normal]", b"AEGIS_APPEARANCE", b"[dark]"])
        self.assertEqual([c.args[0] for c in self.change.call_args_list], [
            ["xcrun", "simctl", "ui", "sim", "appearance", mode] for mode in ("dark", "light")])

    def test_full_device_runs_every_method_once_and_keeps_dark_failure(self):
        self.read.side_effect = ["dark", "light", "dark", "dark"]
        self.invoke.side_effect = [0, 14]
        self.assertEqual(self.run_batches([], "ipad"), 14)
        combined = [m for c in self.invoke.call_args_list for m in c.args[0]]
        self.assertEqual(sorted(combined), native.names("ipad"))
        self.assertEqual(combined[-1], native.DARK_TEST)
        self.assertEqual(self.change.call_args.args[0][-1], "dark")

    def test_dark_only_restores_even_on_exception(self):
        self.read.side_effect = ["light", "dark", "light"]
        self.invoke.side_effect = RuntimeError("interrupted")
        with self.assertRaisesRegex(RuntimeError, "interrupted"):
            self.run_batches([native.DARK_TEST])
        self.assertEqual(self.stream.getvalue(), b"AEGIS_APPEARANCE [dark]\n")
        self.assertEqual(self.change.call_args.args[0][-1], "light")

    @patch("native.time.sleep")
    def test_wrong_readback_fails_before_dark_test(self, sleep):
        self.read.return_value = "light"
        with self.assertRaisesRegex(ValueError, "switch to dark"):
            self.run_batches([native.DARK_TEST])
        self.invoke.assert_not_called()
        self.assertEqual(self.change.call_args.args[0][-1], "light")

    def test_unknown_original_fails_without_mutation(self):
        self.read.return_value = "unavailable"
        with self.assertRaises(ValueError):
            self.run_batches([native.DARK_TEST])
        self.change.assert_not_called()
        self.invoke.assert_not_called()

    def test_other_requests_do_not_change_appearance(self):
        self.run_batches([], "mac")
        self.run_batches(["testDrill"])
        self.assertEqual(self.invoke.call_args_list, [call([], False), call(["testDrill"], False)])
        self.assertEqual(self.stream.getvalue(), b"")
        self.read.assert_not_called()
        self.change.assert_not_called()
