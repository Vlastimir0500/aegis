"""Unit tests for the verification controller. No fixture is a release artifact."""
import json
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import apple_collect
from apple_plan import ALL, parts
import ci
import evidence
import native


def batch_log(methods):
    cases = [f"Test Case '-[AEGISUITests.AEGISUITests {method}]' passed (1 second)." for method in methods]
    return "\n".join(cases + [f"Executed {len(methods)} tests, with 0 failures\n"])


class PipelineTests(unittest.TestCase):
    def test_focus_and_remaining_jobs_are_complete_and_disjoint(self):
        jobs = parts(ALL, [])
        self.assertEqual(apple_collect.required_jobs(jobs, True), {
            "plan", "portable", "engine", "regression", "interaction", "accessibility", "screenshots"})
        for device in evidence.DEVICES:
            groups = [jobs[stage + "-" + device] for stage in ("focus", "ui", "audit")]
            self.assertTrue(all(groups))
            self.assertEqual(sorted(sum(groups, [])), evidence.names(device))
            self.assertFalse(any(name.startswith("testAudit") for name in groups[1]))
        self.assertIn("testAuditMac", jobs["audit-mac"])
        self.assertIn("testDarkAppearance", jobs["focus-iphone"])
        self.assertIn("testAuditProtection", jobs["focus-ipad"])
        self.assertIn("testDarkAppearance", jobs["focus-ipad"])
        self.assertIn("testAuditProtection", jobs["focus-iphone"])
        for device in ("iphone", "ipad"):
            self.assertTrue({"testAuditMessageResultsAndEmptyProgress", "testLandscape",
                             "testLargestTextStillWorks"} <= set(jobs["focus-" + device]))

    def test_apple_jobs_stay_within_the_standard_concurrency_limit(self):
        """Five concurrent macOS jobs on Free, Pro and Team plans. Excess jobs wait, then GitHub cancels them."""
        text = (evidence.ROOT / ".github/workflows/verify.yml").read_text(encoding="utf8")
        pieces = re.split(r"(?m)^  (\w+):$", text.split("\njobs:\n")[1])
        blocks = dict(zip(pieces[1::2], pieces[2::2]))
        plan = parts(ALL, [])

        def width(job, prefix):
            block = blocks[job]
            self.assertIn("xcode-27", block)
            cap = re.search(r"max-parallel: (\d+)", block)
            count = sum(key.startswith(prefix) for key in plan)
            return min(count, int(cap[1])) if cap else count

        # The engine has no ordering against any stage, so it counts towards both.
        self.assertLessEqual(1 + width("regression", "focus-"), 5)
        self.assertLessEqual(1 + width("interaction", "ui-") + width("accessibility", "audit-"), 5)

    def test_filtered_requests_never_expand_to_other_jobs(self):
        jobs = parts(["mac", "ipad"], ["testDrill"])
        self.assertEqual(jobs, {"focus-mac": ["testDrill"], "focus-ipad": ["testDrill"]})
        self.assertEqual(apple_collect.required_jobs(jobs, False), {"plan", "regression", "screenshots"})
        for platforms, tests in (([], []), (["mac"], ["testLandscape"]), (["iphone", "iphone"], []),
                                 (["engine"], ["testDrill"]), (["ipad"], ["testDrill", "testDrill"])):
            with self.assertRaises(ValueError):
                parts(platforms, tests)

    def test_clean_summary_required_per_xctest_invocation(self):
        jobs = parts(["iphone"], [])
        pieces = [f"AEGIS_SEGMENT [{key}]\n" + batch_log(methods) for key, methods in jobs.items()]
        log = "".join(pieces)
        self.assertEqual(evidence.ui_passed(log, "iphone"), evidence.names("iphone"))
        for wrong in (log.replace("0 failures", "1 failure", 1),
                      log.replace("focus-iphone", "audit-iphone"),
                      log.replace(f"Executed {len(jobs['focus-iphone'])} tests", "Executed 0 tests", 1),
                      log + pieces[0], "".join(pieces[:-1]), log + "AUDIT [home] contrast"):
            with self.assertRaises(ValueError):
                evidence.ui_passed(wrong, "iphone")

    def test_dark_and_regular_xctest_summaries_are_independent(self):
        dark = ["testDarkAppearance"]
        normal = ["testAuditMessageResultsAndEmptyProgress"]
        first = "AEGIS_APPEARANCE [normal]\n" + batch_log(normal)
        second = "AEGIS_APPEARANCE [dark]\n" + batch_log(dark)
        combined = first + second
        cases = sorted(dark + normal)
        self.assertEqual(evidence.ui_passed(combined, "iphone", cases), cases)
        self.assertEqual(evidence.ui_passed(second, "ipad", dark), dark)
        for wrong in (second + first, first + second + second,
                      first + second.replace("0 failures", "1 failure"),
                      first.replace("Executed 1", "Executed 0") + second,
                      combined.replace("[dark]", "[normal]"),
                      combined.replace("[normal]", "[invalid]"), first, second):
            with self.assertRaises(ValueError):
                evidence.ui_passed(wrong, "iphone", cases)

    def test_segment_metadata_and_raw_logs_are_rechecked(self):
        jobs = parts(["iphone"], [])
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            out = root / "out"
            out.mkdir()
            sources = {}
            for idx, (key, methods) in enumerate(jobs.items(), 1):
                p = root / key
                p.mkdir()
                sources[key] = p
                (p / "iphone.log").write_bytes(batch_log(methods).encode())
                (p / "ios-build.log").write_bytes(b"** TEST BUILD SUCCEEDED **\n")
                (p / "versions.txt").write_bytes(b"Xcode 27.2\nBuild fixture\nmacOS\n27\nbuild\n")
                device = dict(runtime="sim.iOS-27-2", sdk=[27, 2],
                              devices={"iphone": {"deviceTypeIdentifier": "iPhone-17"}})
                (p / "destinations.json").write_text(json.dumps(device))
                record = dict(schema=1, commit="a"*40, run="30", attempt="1", runner="xcode-27", segment=key,
                              check_run=str(idx), clean=True, started_dirty=False, tests=methods,
                              platforms=["iphone"], files=evidence.manifest(p),
                              gates={"ios-build": "passed", "iphone": "passed"})
                (p / "record.json").write_text(json.dumps(record))
            apple_collect.collect(sources, out, jobs)
            apple_collect.index_photos(sources, out, "a"*40, "30", "1")

            def verify():
                apple_collect.verify_parts(out, jobs, "a"*40, "30", "1", "xcode-27")

            verify()
            p = out / "segments/audit-iphone/record.json"
            for changes in (dict(check_run="1"), dict(commit="b"*40), dict(run="99"), dict(attempt="2"),
                            dict(segment="ui-iphone"), dict(tests=[]), dict(started_dirty=True),
                            dict(gates={"iphone": "passed", "ios-build": "failed"})):
                p.write_text(json.dumps({**record, **changes}))
                with self.subTest(changes=changes), self.assertRaises(ValueError):
                    verify()
            p.write_text(json.dumps(record))
            original = (out / "iphone.log").read_bytes()
            (out / "iphone.log").write_bytes(original + b"extra")
            with self.assertRaisesRegex(ValueError, "Changed combined"):
                verify()
            (out / "iphone.log").write_bytes(original)
            (p.parent / "destinations.json").write_text(json.dumps({**device, "runtime": "sim.iOS-27-1"}))
            p.write_text(json.dumps({**record, "files": evidence.manifest(p.parent)}))
            with self.assertRaisesRegex(ValueError, "expected iOS"):
                verify()

    def test_appearance_evidence_requires_successful_run_and_restoration(self):
        good = "AEGIS_APPEARANCE_READY dark\nDark XCTest exit=0\nAEGIS_APPEARANCE_RESTORED light\n"
        evidence.check_appearance(good, "iphone")
        for bad in ("", good.replace("READY dark", "READY light"), good.replace("exit=0", "exit=65"),
                    good.split("AEGIS_APPEARANCE_RESTORED")[0], good + "AEGIS_SIMULATOR_ERROR timeout",
                    good + good, "\n".join(reversed(good.splitlines()))):
            with self.assertRaises(ValueError):
                evidence.check_appearance(bad, "ipad")

    def test_simctl_timeouts_are_not_xctest_or_allocation_failures(self):
        job = dict(conclusion="failure", steps=[1])
        for log in ("subprocess.TimeoutExpired: Command '['xcrun', 'simctl', 'ui', '123', 'appearance']' timed out after 30 seconds",
                    "AEGIS_SIMULATOR_ERROR bootstatus timeout"):
            self.assertEqual(ci.classify(job, log=log), "toolchain or simulator")
        self.assertEqual(ci.classify(job, log="AEGISUITests.swift:99: error: Failed to get matching snapshot"),
                         "build or test failure")

    def test_truncated_captures_block_qualification(self):
        with TemporaryDirectory() as tmp:
            base = Path(tmp)
            (base / "source/iphone").mkdir(parents=True)
            (base / "source/iphone/01-home.jpg").write_bytes(b"\xff\xd8\xff")
            with self.assertRaisesRegex(ValueError, "truncated"):
                apple_collect.index_photos({"ui-iphone": base / "source"}, base / "out", "a"*40, "3", "1")

    def test_preboot_does_not_launch_xctest_on_a_stalled_simulator(self):
        with TemporaryDirectory() as tmp, patch.object(native.subprocess, "call") as call:
            call.side_effect = subprocess.TimeoutExpired("xcrun", 240)
            with self.assertRaisesRegex(ValueError, "failed to boot"):
                native.boot("TEST", Path(tmp) / "boot.log")
            self.assertEqual(call.call_args.args[0], ["xcrun", "simctl", "bootstatus", "TEST", "-b"])

    def test_simulator_must_launch_the_app_promptly_before_xctest(self):
        """50452885108: the first launch timed out on both devices after a complete boot."""
        def run(launches, limit=600, loads=(2.0,)):
            now, commands, busy = [0.0], [], iter(loads)
            times = iter(launches)
            def call(command, **options):
                commands.append(command[2])
                cost = next(times, launches[-1]) if command[2] == "launch" else 1
                now[0] += min(cost, options["timeout"])
                if cost > options["timeout"]:
                    raise subprocess.TimeoutExpired(command, options["timeout"])
                return 0
            with TemporaryDirectory() as tmp, patch.object(native.subprocess, "call", side_effect=call):
                log = Path(tmp) / "boot.log"
                try:
                    native.settle("TEST", log, Path("AEGIS.app"), limit=limit, clock=lambda: now[0],
                                  sleep=lambda seconds: now.__setitem__(0, now[0] + seconds),
                                  load=lambda: (next(busy, loads[-1]), 0, 0))
                finally:
                    text = log.read_text(encoding="utf8")
            return commands, text
        commands, text = run([200, 40, 3, 30, 4, 2])
        self.assertEqual(commands.count("launch"), 6)
        self.assertEqual((commands.count("install"), commands[-1]), (1, "uninstall"))
        self.assertIn("AEGIS_SIMULATOR_SETTLED", text)
        with self.assertRaisesRegex(ValueError, "did not settle"):
            run([60])
        self.assertRegex(run([1], loads=(900.0, 700.0, 0.5))[1], r"AEGIS_HOST quiet load=0\.5 .*waited=20s")
        # A busy host is recorded and bounded. It is neither a pass nor a failure.
        self.assertRegex(run([1], loads=(900.0,))[1], r"AEGIS_HOST still busy .*waited=480s")

    def test_parallel_job_failure_is_not_an_allocation_retry(self):
        failed = dict(id=4, conclusion="failure", steps=[], runner_name="")
        results = dict(jobs=[dict(id=1, conclusion="success"), failed, dict(failed, id=5)])
        notes = [{"message": "The job was not acquired by Runner of type hosted"}]
        with patch.object(ci, "api", side_effect=[results, notes, []]):
            self.assertEqual(ci.status({"id": 100}), "undetermined")
        with patch.object(ci, "api", side_effect=[results, notes, notes]):
            self.assertEqual(ci.status({"id": 100}), "allocation")

    def test_no_duplicate_when_push_run_is_indexing(self):
        sha = "a"*40
        run = dict(id=42, head_sha=sha, status="completed", conclusion="success", run_attempt=1,
                   display_title="Verify xcode-27 | engine mac iphone ipad | all", html_url="example")
        responses = [{"workflow_runs": []}, {"workflow_runs": [run]}, run]
        with patch.object(ci, "api", side_effect=responses), patch.object(ci, "require_remote"), \
                patch.object(ci, "download") as download, patch.object(ci, "validate"), \
                patch.object(ci.time, "sleep"), patch.object(ci, "gh") as gh:
            ci.watch(sha, "verify.yml", ALL, [], "xcode-27", 3, "dev")
            gh.assert_not_called()
            download.assert_called_once_with(run, "apple")
