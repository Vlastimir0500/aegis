"""Simulator appearance control tests. No simulator state or release records are used."""
from io import BytesIO, StringIO
import subprocess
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
        self.read, self.change = Mock(), Mock()

        def request(command, trace, deadline):
            return self.read(command) if command[-1] == "appearance" else self.change(command)

        patch("native.simulator_ui", side_effect=request).start()
        self.addCleanup(patch.stopall)

    def run_batches(self, tests, device="iphone", *, fresh=False):
        return native.ui_batches(device, tests, "sim", self.stream, self.log, self.invoke, fresh=fresh)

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

    def test_fresh_host_runs_ordinary_suite_before_first_appearance_query(self):
        def launch(methods, dark):
            if not dark:
                self.read.assert_not_called()
                self.change.assert_not_called()
            return 0

        self.invoke.side_effect = launch
        self.read.side_effect = ["Light", "Dark", "Light"]
        self.assertEqual(self.run_batches([native.DARK_TEST, "testDrill"], fresh=True), 0)
        self.assertEqual(self.invoke.call_args_list, [call(["testDrill"], False), call([native.DARK_TEST], True)])
        trace = self.log.read_text()
        self.assertIn("AEGIS_APPEARANCE_READY dark", trace)
        self.assertIn("AEGIS_APPEARANCE_RESTORED light", trace)

    def test_exhausted_probe_keeps_ordinary_results_without_claiming_dark(self):
        self.read.side_effect = ValueError("simctl ui failed (timeout)")
        with self.assertRaisesRegex(ValueError, "timeout"):
            self.run_batches([native.DARK_TEST, "testDrill"], fresh=True)
        self.assertEqual(self.stream.getvalue(), b"AEGIS_APPEARANCE [normal]\n")
        self.invoke.assert_called_once_with(["testDrill"], False)
        self.change.assert_not_called()
        trace = self.log.read_text()
        self.assertIn("Ordinary XCTest exit=0", trace)
        self.assertIn("AEGIS_SIMULATOR_ERROR", trace)
        self.assertNotIn("AEGIS_APPEARANCE_READY", trace)

    def test_failed_restore_blocks_success_even_if_dark_passed(self):
        self.read.side_effect = ["light", "dark", ValueError("read failed")]
        with self.assertRaisesRegex(ValueError, "read failed"):
            self.run_batches([native.DARK_TEST], fresh=True)
        self.invoke.assert_called_once_with([native.DARK_TEST], True)
        self.assertEqual(self.change.call_args.args[0][-1], "light")
        self.assertNotIn("AEGIS_APPEARANCE_RESTORED", self.log.read_text())


class SimulatorLifecycleTests(unittest.TestCase):
    command = ["xcrun", "simctl", "ui", "sim", "appearance"]

    def setUp(self):
        self.trace = StringIO()
        self.run = patch("native.subprocess.run").start()
        self.sleep = patch("native.time.sleep").start()
        self.addCleanup(patch.stopall)

    def query(self):
        return native.simulator_ui(self.command, self.trace, native.time.monotonic() + 150)

    def test_cold_timeout_then_service_busy_then_readback(self):
        def launch(command, *, stdin, stdout, stderr, timeout):
            self.assertEqual(command, self.command)
            self.assertEqual(stdin, subprocess.DEVNULL)
            self.assertNotEqual(stdout, subprocess.PIPE)
            self.assertEqual(timeout, 60)
            if self.run.call_count == 1:
                raise subprocess.TimeoutExpired(command, timeout)
            if self.run.call_count == 2:
                stderr.write(b"Service temporarily unavailable")
                return subprocess.CompletedProcess(command, 1)
            stdout.write(b"Light\n")
            return subprocess.CompletedProcess(command, 0)

        self.run.side_effect = launch
        self.assertEqual(self.query(), "Light")
        self.assertEqual(self.sleep.call_args_list, [call(1), call(2)])
        self.assertIn("timeout elapsed=", self.trace.getvalue())
        self.assertIn("Service temporarily unavailable", self.trace.getvalue())
        self.assertIn("stdout='Light'", self.trace.getvalue())

    def test_permanent_failure_is_not_retried(self):
        self.run.return_value = subprocess.CompletedProcess(self.command, 64)
        with self.assertRaisesRegex(ValueError, "exit=64"):
            self.query()
        self.run.assert_called_once()
        self.sleep.assert_not_called()

    def test_timeouts_are_bounded_and_deadlines_are_honored(self):
        self.run.side_effect = subprocess.TimeoutExpired(self.command, 60)
        with self.assertRaisesRegex(ValueError, "timeout"):
            self.query()
        self.assertEqual(self.run.call_count, 3)
        with self.assertRaisesRegex(ValueError, "deadline"):
            native.simulator_ui(self.command, self.trace, native.time.monotonic() - 1)
        self.assertEqual(self.run.call_count, 3)

    @patch("native.subprocess.call")
    def test_shutdown_timeout_appends_to_boot_evidence(self, invoke):
        invoke.side_effect = [0, subprocess.TimeoutExpired("shutdown", 60)]
        with TemporaryDirectory() as tmp:
            log = Path(tmp) / "boot.log"
            native.boot("sim", log)
            self.assertFalse(native.lifecycle("sim", log, "shutdown", 60))
            self.assertEqual(invoke.call_args.args[0], ["xcrun", "simctl", "shutdown", "sim"])
            self.assertEqual(invoke.call_args.kwargs["timeout"], 60)
            self.assertIn("bootstatus exit=0", log.read_text())
            self.assertIn("AEGIS_SIMULATOR_ERROR shutdown", log.read_text())
