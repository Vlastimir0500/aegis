"""Fail-closed regression tests. Every synthetic fixture stays in a temporary directory."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from ci import backoff, classify, failed_cases, matches, title_pending
from evidence import NATIVE, names, source_tests, swift_count, ui_passed, validate, manifest
from native import devices


class VerificationTests(unittest.TestCase):
    def test_iphone_message_audit_requires_each_group_at_each_stop(self):
        from evidence import check_phone_results
        lines = []
        for page in ("check-strong", "dark-protection", "no-cues", "message-cues", "largest-protection"):
            stops = ["opened", "0-1"]
            if page in ("check-strong", "dark-protection"):
                stops.append("selected")
            for stop in stops:
                key = f"{page} {stop}"
                lines.extend([f"AEGIS_AUDIT_START [{key}]", f"AEGIS_CUE_HEADING [{key}]",
                              f"AEGIS_PIXELS [{key}] words=4 failures=0 weakest=8.30"])
                for phase in ("contrast", "remaining", "dynamicType"):
                    lines.extend([f"AEGIS_AX_BEGIN [{key} {phase}]", f"AEGIS_AX_END [{key} {phase}] seconds=1"])
            lines.append(f"AUDITED [{page}] area 1: 2 positions")
        log = "\n".join(lines)
        check_phone_results(log)
        end = "AEGIS_AX_END [dark-protection 0-1 contrast]"
        expired = "AEGIS_AX_TIMEOUT [dark-protection 0-1 contrast] code=-56\n"
        # 50437903792: a repeated request stalled again, so none is accepted.
        for old, new in ((end, expired), (end, expired + end), (end, expired * 2 + end), (" remaining]", " contrast]"),
                         (" dynamicType]", "]"), ("AEGIS_CUE_HEADING", "missing"),
                         ("0-1", "0-2"), ("2 positions", "3 positions"),
                         ("failures=0", "failures=1"), ("weakest=8.30", "weakest=4.49"), ("words=4", "words=0"),
                         ("weakest=8.30", "weakest=none"), ("AEGIS_PIXELS [no-cues 0-1] words=4 failures=0 weakest=8.30\n", "")):
            with self.subTest(old=old, new=new), self.assertRaises(ValueError):
                check_phone_results(log.replace(old, new, 1))

    def test_both_mobile_suites_require_stable_layout_and_full_audit_at_every_stop(self):
        from evidence import checkpoints, check_mobile_batches
        for device in ("ipad", "iphone"):
            lines = []
            for page in checkpoints(device):
                stops = ["opened", "0-1"]
                if page in ("dark-protection", "check-strong"):
                    stops.append("selected")
                if page == "protection":
                    stops.append("reviewed")
                if page == "launcher":
                    stops.extend(["1-top", "1-1"])
                for stop in stops:
                    key = f"{page} {stop}"
                    lines.append(f"AEGIS_AUDIT_START [{key}]")
                    lines.append(f"AEGIS_PIXELS [{key}] words=3 failures=0 weakest=8.30")
                    if device == "iphone":
                        lines.append(f"AEGIS_CUE_HEADING [{key}]")
                    for phase in ("contrast", "remaining", "dynamicType"):
                        lines.append(f"AEGIS_AX_BEGIN [{key} {phase}]")
                        if phase == "dynamicType":
                            lines.append(f"AEGIS_LAYOUT [{key}]")
                        lines.append(f"AEGIS_AX_END [{key} {phase}] seconds=1")
                lines.append(f"AUDITED [{page}] area 1: 2 positions")
                if page == "launcher":
                    lines.append(f"AUDITED [{page}] area 2: 2 positions")
            log = "\n".join(lines)
            check_mobile_batches(log, device)
            def interrupted(*keys):
                changed = log
                for key in keys:
                    end = f"AEGIS_AX_END [{key}]"
                    changed = changed.replace(end, f"AEGIS_AX_TIMEOUT [{key}] code=-56\n" + end)
                return changed
            edge = "\nAEGIS_EDGE [home 0-1] moved=8 limit=42 end=true"
            check_mobile_batches(log + edge + "\nAEGIS_EDGE [home opened] moved=-9 limit=24 end=false", device)
            # 50437903792: a repeated request stalled again and kept running.
            for bad in (interrupted("home 0-1 contrast"), interrupted("home 0-1 remaining"),
                        log + edge.replace("moved=8", "moved=44"), log + edge.replace("moved=8", "moved=-8"),
                        log + edge.replace("42", "90"), log + edge.replace("true", "false"),
                        log + edge.replace("0-1", "0-9"), log + edge.replace("moved=8", "moved=")):
                with self.subTest(device=device), self.assertRaises(ValueError):
                    check_mobile_batches(bad, device)
            self.check_hidden_text(log, device)
            for marker in ("AEGIS_LAYOUT [protection reviewed]", "AEGIS_AX_BEGIN [largest-guide opened contrast]",
                           "AEGIS_AX_END [launcher 1-1 remaining]", "AEGIS_AX_END [check-strong selected dynamicType]",
                           "AEGIS_AUDIT_START [dark-protection selected]"):
                with self.subTest(device=device, marker=marker), self.assertRaises(ValueError):
                    check_mobile_batches(log.replace(marker, ""), device)

    def check_hidden_text(self, log, device):
        """50452885108: the audit judged the clock instead of text under the bar."""
        from evidence import check_mobile_batches
        hidden = ("\nAEGIS_HIDDEN [message-cues 0-1] area=result page=157.0 x=102.0 height=24.0 "
                  "frame=15.0:39.0 view=98.0:1180.0 label='Don’t reply [now] label='x''")
        shown = ("\nAEGIS_SHOWN [message-cues opened] area=result page=157.0 x=102.0 height=24.0 "
                 "frame=255.0:279.0 view=98.0:1180.0 label='Don’t reply [now] label='x''")
        check_mobile_batches(log + hidden + shown, device)
        visible = hidden.replace("frame=15.0:39.0", "frame=115.0:139.0")
        for bad in (hidden, shown, visible + shown, hidden + shown + shown,
                    hidden + shown.replace("255.0:279.0", "85.0:109.0"),    # still cut by the bar
                    hidden + shown.replace("page=157.0", "page=357.0"),      # another text with the same words
                    hidden + shown.replace("[now]", "[later]"), hidden + shown.replace("opened", "0-7"),
                    hidden.replace("message-cues 0-1", "check-strong selected") + shown.replace("message-cues", "check-strong"),
                    hidden.replace("height=24.0 frame=15.0:39.0", "height=1200.0 frame=-20.0:1180.0") + shown,
                    hidden.replace("area=result ", "") + shown, hidden + shown.replace("opened", "0-1") + hidden):
            with self.subTest(device=device, bad=bad), self.assertRaises(ValueError):
                check_mobile_batches(log + bad, device)
        # An extra stop must be complete, numbered and follow its own sweep.
        batch = "\n".join(line for line in log.splitlines() if "[home 0-1" in line).replace("home 0-1", "home proof-1")
        def insert(lines):
            end = "AEGIS_AX_END [home 0-1 dynamicType] seconds=1\n"
            self.assertEqual(log.count(end), 1)
            return log.replace(end, end + lines + "\n")
        check_mobile_batches(insert(batch), device)
        for bad in (batch.replace("proof-1", "proof-2"), batch.replace("proof-1", "selected-proof-1"),
                    batch.replace("AEGIS_PIXELS", "PIXELS"), batch.rsplit("\n", 1)[0]):
            with self.subTest(device=device), self.assertRaises(ValueError):
                check_mobile_batches(insert(bad), device)

    def test_every_audit_must_report_success_once(self):
        from evidence import checkpoints, audit_passed
        for platform in ("mac", "iphone", "ipad"):
            expected = [f"AEGIS_OFFSET [{name} 0] 0/0 height=500\nAUDITED [{name}] area 1: 1 positions\nAEGIS_AUDIT_OK [{name}] areas=1"
                        for name in checkpoints(platform)]
            audit_passed("\n".join(expected), platform)
            for bad in (expected[1:], expected + expected[:1], []):
                with self.assertRaisesRegex(ValueError, "incomplete audit"):
                    audit_passed("\n".join(bad), platform)

    def test_scroll_evidence_requires_each_area_exactly_once(self):
        from evidence import checkpoints, audit_passed
        for platform in ("mac", "iphone", "ipad"):
            valid = "\n".join(
                f"AEGIS_OFFSET [{name} 0] 0/0 height=500\n" +
                "".join(f"AEGIS_OFFSET [{name} 1] {n*100}/3900 height=225\n" for n in range(40)) +
                f"AUDITED [{name}] area 1: 1 positions\nAUDITED [{name}] area 2: 40 positions\n"
                f"AEGIS_AUDIT_OK [{name}] areas=2" for name in checkpoints(platform))
            audit_passed(valid, platform)
            for bad in (valid.replace(" areas=2", ""), valid.replace("areas=2", "areas=0", 1),
                        valid.replace("areas=2", "areas=3", 1), valid.split("\n", 1)[1],
                        valid.replace("area 1:", "area 2:", 1), valid.replace("1 positions", "0 positions", 1),
                        valid.replace("40 positions", "41 positions", 1), valid + "\nAUDIT [home] contrast",
                        valid + "\nAEGIS_AUDIT_OK [home]", valid + "\nAUDITED [absent] area 1: 1 positions"):
                with self.subTest(platform=platform, bad=bad[:100]), self.assertRaises(ValueError):
                    audit_passed(bad, platform)

    def test_rejects_unfinished_repeated_or_gapped_scroll_offsets(self):
        from evidence import checkpoints, audit_passed
        valid = "\n".join(
            f"AEGIS_OFFSET [{n} 0] 0/600 height=500\nAEGIS_OFFSET [{n} 0] 300/600 height=500\n"
            f"AEGIS_OFFSET [{n} 0] 600/600 height=500\nAUDITED [{n}] area 1: 3 positions\n"
            f"AEGIS_AUDIT_OK [{n}] areas=1" for n in checkpoints("mac"))
        audit_passed(valid, "mac")
        for old, new in (("] 0/600", "] 7/600"), ("300/600", "0/600"), ("300/600", "495/600"),
                         ("600/600", "490/600"), ("600/600", "490/490"),
                         ("300/600", "300/490"), ("height=500", "height=0"), ("0/600", "0/-1")):
            with self.subTest(new=new), self.assertRaises(ValueError):
                audit_passed(valid.replace(old, new, 1), "mac")

    def test_exporter_preserves_named_audit_diagnostics(self):
        import re
        from evidence import ROOT
        from export_photos import named_capture
        source = (ROOT / "AEGISUITests/AEGISUITests.swift").read_text(encoding="utf8")
        captures = re.findall(r'\bphoto\("([^"]+)"', source)
        self.assertTrue(captures)
        for prefix in ("audit-interrupted-", "audit-missing-", "audit-unreachable-", "audit-incomplete-"):
            self.assertTrue(any(name.startswith(prefix) for name in captures), prefix)
        self.assertEqual([name for name in captures if not named_capture(name)], [])
        for automatic in ("Screen Recording.mov", "Screenshot.png", "Failure Screenshot"):
            self.assertFalse(named_capture(automatic))

    def test_preview_matches_app_rules(self):
        import subprocess
        import sys
        from evidence import ROOT
        subprocess.run([sys.executable, ROOT / "tools/preview/generate.py", "--check"], check=True)

    def test_protection_replay_excludes_timing_only(self):
        from evidence import ROOT, check_protection
        path = ROOT / "docs/results/protection.json"
        baseline = json.loads(path.read_bytes())
        with TemporaryDirectory() as folder:
            sample = Path(folder) / "protection.json"
            baseline["microsecondsPerMessage"] *= 2
            sample.write_text(json.dumps(baseline))
            check_protection(sample)
            for field in ("messages", "atLeastStrong", "atLeastWorthChecking"):
                modified = json.loads(path.read_bytes())
                modified["corpora"][-1]["labels"]["smishing"][field] -= 1
                sample.write_text(json.dumps(modified))
                with self.assertRaises(ValueError):
                    check_protection(sample)
            baseline["splitAudit"]["heldOutMatchingTuning"]["smishing"] = 0
            sample.write_text(json.dumps(baseline))
            with self.assertRaisesRegex(ValueError, "overlap"):
                check_protection(sample)

    def test_protection_and_audits_cannot_drop_from_plan(self):
        from evidence import PORTABLE
        self.assertIn("protection", PORTABLE)
        for device in ("mac", "iphone", "ipad"):
            methods = names(device)
            self.assertIn("testProtectionFromCheckToSomeoneToAsk", methods)
            self.assertIn("testAuditMac" if device == "mac" else "testAuditProtection", methods)
            if device != "mac":
                self.assertIn("testAuditLauncherBeforeHelp", methods)
                self.assertIn("testAuditRehearsal", methods)
            self.assertEqual(len(set(methods)), len(methods))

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
        # Recorded form of the three missing jobs in run 50332190562.
        cancelled = dict(job, conclusion="cancelled")
        self.assertEqual(classify(cancelled, note), "allocation")
        self.assertEqual(classify(job), "undetermined")
        self.assertEqual(classify(dict(job, steps=[1]), note, "Test Case 'x' failed"), "build or test failure")
        # A person cancelling, or a job that started, is never a runner shortage.
        self.assertEqual(classify(cancelled), "cancelled")
        self.assertEqual(classify(dict(cancelled, steps=[1]), note), "cancelled")
        self.assertEqual(classify(dict(cancelled, runner_name="GitHub Actions 1"), note), "cancelled")
        self.assertEqual(classify(dict(cancelled, conclusion="success"), note), "passed")
        self.assertEqual([backoff(i) for i in range(1, 6)], [1800, 3600, 7200, 7200, 7200])

    def test_shortage_never_hides_a_genuine_failure(self):
        from unittest.mock import patch
        import ci
        note = [dict(message="The job was not acquired by Runner of type hosted even after multiple attempts")]
        missing = dict(id=1, name="focus-mac", steps=[], runner_name="", conclusion="cancelled")
        broken = dict(id=2, name="focus-ipad", steps=[1], runner_name="GitHub Actions 2", conclusion="failure")
        gate = dict(id=3, name="Release qualification and diagnostics", steps=[1], runner_name="x", conclusion="failure")
        for jobs, reason in (([missing, gate], "allocation"), ([missing, broken, gate], "build or test failure"),
                             ([broken, missing, gate], "build or test failure")):
            with self.subTest(reason=reason), patch.object(ci, "gh", return_value="Test Case 'x' failed"), \
                    patch.object(ci, "api", side_effect=lambda e: dict(jobs=jobs) if e.endswith("jobs")
                                 else (note if e.startswith("check-runs/1/") else [])):
                self.assertEqual(ci.status(dict(id=9)), reason)

    def test_shortage_and_test_failure_raise_different_errors(self):
        from unittest.mock import patch
        import ci
        title = "Verify xcode-27 | engine mac iphone ipad | all"
        run = dict(id=9, head_sha="a", display_title=title, run_attempt=1, status="completed",
                   conclusion="failure", html_url="")
        for reason, shortage in (("allocation", True), ("build or test failure", False), ("cancelled", False),
                                 ("toolchain or simulator", False), ("undetermined", False)):
            with self.subTest(reason=reason), patch.object(ci, "api", return_value=run), \
                    patch.object(ci, "status", return_value=reason), patch.object(ci, "recover"), \
                    patch.object(ci, "gh") as gh, self.assertRaises(ValueError) as caught:
                ci.wait_for_run("a", title, 9, 1, "dev", "apple")
            self.assertEqual(isinstance(caught.exception, ci.AllocationFailure), shortage)
            gh.assert_not_called()

    def test_reads_survive_a_short_outage_only(self):
        from unittest.mock import patch
        import subprocess
        import ci
        error = subprocess.CalledProcessError(1, "gh")
        with patch.object(ci, "gh", side_effect=[error, '{"ok": 1}']), patch.object(ci.time, "sleep"):
            self.assertEqual(ci.api("x"), {"ok": 1})
        with patch.object(ci, "gh", side_effect=error) as gh, patch.object(ci.time, "sleep"):
            with self.assertRaises(subprocess.CalledProcessError):
                ci.api("x")
            self.assertEqual(gh.call_count, 4)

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
        self.assertGreaterEqual(total, 128)
        valid = f"Test run with {total} tests in 14 suites passed"
        self.assertEqual(swift_count(valid), total)
        for log in ("Executed 0 tests, with 0 failures", f"Test run with {total-1} tests passed",
                    "Test run with 102 tests passed", valid + "\n1 test skipped",
                    "Test run with 1 test failed\n" + valid, valid + "\n" + valid):
            with self.assertRaises(ValueError):
                swift_count(log)

    def test_dispatch_only_published_branch_tip(self):
        from unittest.mock import patch
        import ci
        sha = "a" * 40
        ref = {"ref": "refs/heads/review/dev", "object": {"sha": sha}}
        with patch.object(ci, "api", return_value=ref) as api:
            ci.require_remote("review/dev", sha)
            api.assert_called_once_with("git/ref/heads/review/dev")
            for branch, revision in [("", sha), ("main", sha), ("review/dev", "b" * 40)]:
                with self.subTest(branch=branch), self.assertRaises(ValueError):
                    ci.require_remote(branch, revision)

    def test_cancelled_run_preserves_failure_and_interruption(self):
        from unittest.mock import patch
        import ci
        sha = "a" * 40
        run = dict(id=77, run_attempt=2, head_sha=sha, status="completed", conclusion="cancelled",
                   display_title="Verify xcode-27 | iphone | all")
        cases = names("iphone")[:3]
        self.assertEqual(classify(dict(conclusion="timed_out")), "timed out")
        self.assertEqual(classify(dict(conclusion="cancelled"), "Job exceeded the maximum execution time"), "timed out")
        with TemporaryDirectory() as folder:
            path = Path(folder)
            lines = [f"Test Case '-[AEGISUITests.AEGISUITests {case}]' started." for case in cases]
            lines.insert(1, lines[0].replace("started", "passed"))
            lines.insert(3, lines[2].replace("started", "failed"))
            (path / "iphone.log").write_text("\n".join(lines))
            self.assertEqual(ci.failed_cases(path), {"iphone": [cases[1]]})
            self.assertEqual(ci.affected_cases(path, interrupted=True), {"iphone": [cases[2]]})
            run["html_url"] = "example"
            responses = [{"workflow_runs": [run]}, run, {"jobs": [dict(id=1, conclusion="cancelled")]},
                         [], {"artifacts": [dict(name=f"apple-{sha}-2", expired=False)]}]
            with patch.object(ci, "api", side_effect=responses), patch.object(ci, "gh") as gh, \
                    patch.object(ci, "download", return_value=path) as download:
                with self.assertRaisesRegex(ValueError, "cancelled"):
                    ci.watch(sha, "verify.yml", ["iphone"], [], "xcode-27", 3, "dev")
                download.assert_called_once_with(run, "apple")
                gh.assert_not_called()

    def test_recovery_never_combines_attempts(self):
        from unittest.mock import patch
        import ci
        sha = "a" * 40
        run = dict(id=77, run_attempt=2, head_sha=sha)
        old = [dict(name=f"apple-{sha}-1", expired=False), dict(name=f"apple-{sha}-2", expired=True),
               dict(name=f"portable-{sha}-2", expired=False)]
        with patch.object(ci, "api", return_value={"artifacts": old}), patch.object(ci, "download") as download:
            ci.recover(run, "apple")
            download.assert_not_called()
