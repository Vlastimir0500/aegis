"""Fail-closed regression tests. Every synthetic fixture stays in a temporary directory."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from ci import backoff, classify, failed_cases, matches, title_pending
from evidence import NATIVE, names, source_tests, swift_count, ui_passed, validate, manifest
from native import devices


class VerificationTests(unittest.TestCase):
    def test_requires_every_gate_exactly_once(self):
        with TemporaryDirectory() as folder:
            path = Path(folder)
            gates = dict.fromkeys(NATIVE, "passed")
            data = dict(schema=1, clean=True, files={}, commit="a"*40, gates=gates)
            for bad in ({}, {**gates, "mac": "failed"}, {**gates, "iphone": "skipped"},
                        dict(list(gates.items())[:-1]), {**gates, "test": "passed"}):
                with self.subTest(gates=bad):
                    (path/"record.json").write_text(json.dumps(dict(data, gates=bad)))
                    with self.assertRaisesRegex(ValueError, "gates"):
                        validate(path, "a"*40, "native")
            (path/"record.json").write_text(json.dumps(data))
            with self.assertRaisesRegex(ValueError, "outdated"):
                validate(path, "b"*40, "native")
            (path/"mac.log").write_text("changed")
            with self.assertRaisesRegex(ValueError, "files"):
                validate(path, "a"*40, "native")
            self.assertEqual(list(manifest(path)), ["mac.log"])

    def test_ignores_empty_success_after_failure(self):
        name = names("mac")[0]
        valid = f"Test Case '-[AEGISUITests.AEGISUITests {name}]' passed (1 second).\nExecuted 1 test, with 0 failures"
        self.assertEqual(ui_passed(valid, "mac", [name]), [name])
        for log in (valid.replace("passed", "failed")+"\nExecuted 0 tests, with 0 failures",
                    "Executed 0 tests, with 0 failures", valid, valid+valid):
            with self.assertRaises(ValueError):
                ui_passed(log, "mac")

    def test_no_skipped_or_unresolved_audits(self):
        names_ = names("iphone")
        log = "\n".join(f"Test Case '-[AEGISUITests.AEGISUITests {n}]' passed" for n in names_)
        log += f"\nExecuted {len(names_)} tests, with 0 failures"
        self.assertEqual(ui_passed(log, "iphone"), names_)
        for bad in (log+"\nAUDIT [message] contrast", log.replace("passed", "skipped", 1)):
            with self.assertRaises(ValueError):
                ui_passed(bad, "iphone")

    def test_only_retry_confirmed_allocation(self):
        note = "The job was not acquired by Runner of type hosted even after multiple attempts"
        job = dict(steps=[], runner_name="", conclusion="failure")
        self.assertEqual(classify(job, note), "allocation")
        self.assertEqual(classify(job), "undetermined")
        self.assertEqual(classify(dict(job, steps=[1]), note, "Test Case 'x' failed"), "build or test failure")
        self.assertEqual(classify(dict(job, conclusion="cancelled"), note), "cancelled")
        self.assertEqual([backoff(i) for i in range(1, 6)], [60, 120, 240, 240, 240])

    def test_one_failed_method(self):
        with TemporaryDirectory() as folder:
            p = Path(folder)
            method = names("mac")[0]
            (p/"mac.log").write_text(f"Test Case '-[AEGISUITests.AEGISUITests {method}]' failed\n"*2)
            (p/"iphone.log").write_text(f"Test Case '-[AEGISUITests.AEGISUITests {method}]' passed")
            self.assertEqual(failed_cases(p), {"mac": [method]})

    def test_same_scope_and_commit(self):
        run = {"head_sha":"abc", "display_title":"Verify xcode-27 | mac | all"}
        self.assertTrue(matches(run, "abc", run["display_title"]))
        self.assertFalse(matches(run, "old", run["display_title"]))
        self.assertFalse(matches(run, "abc", "Verify xcode-27 | mac | testDrill"))

    def test_waits_only_for_unevaluated_run_name(self):
        title = "Verify xcode-27 | engine mac iphone ipad | all"
        run = {"head_sha": "a", "status": "queued", "display_title": "Verify"}
        self.assertTrue(title_pending(run, "a", title))
        self.assertFalse(title_pending({**run, "status": "completed"}, "a", title))
        self.assertFalse(title_pending(run, "b", title))
        self.assertFalse(title_pending({**run, "display_title": "Verify xcode-27 | mac | all"}, "a", title))

    def test_no_unsupported_runtime_or_mixed_build(self):
        phone, pad = {"name":"iPhone 17"}, {"name":"iPad Air 11-inch (M4)"}
        payload = {"devices": {"sim.iOS-27-1":[phone], "sim.iOS-27-2":[phone,pad], "sim.iOS-27-0":[phone,pad]}}
        self.assertEqual(devices(payload, (27,1), ["iphone","ipad"])[0], "sim.iOS-27-0")
        self.assertEqual(devices(payload, (27,2), ["ipad"])[0], "sim.iOS-27-2")
        pad["isAvailable"] = False
        with self.assertRaises(ValueError):
            devices(payload, (27,2), ["ipad"])

    def test_cannot_count_partial_engine(self):
        total = source_tests()
        self.assertGreaterEqual(total, 119)
        valid = f"Test run with {total} tests in 14 suites passed"
        self.assertEqual(swift_count(valid), total)
        for log in ("Executed 0 tests, with 0 failures", f"Test run with {total-1} tests passed",
                    "Test run with 102 tests passed", valid + "\n1 test skipped",
                    "Test run with 1 test failed\n" + valid, valid + "\n" + valid):
            with self.assertRaises(ValueError):
                swift_count(log)
