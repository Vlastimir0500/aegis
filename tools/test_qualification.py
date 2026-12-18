"""Qualify and resume against isolated fixtures. No GitHub calls or release writes."""
import hashlib
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
import zipfile

import ci
import package
import qualification as q

SHA = "a" * 40


def run(n, **changes):
    row = dict(id=n, run_number=n, run_attempt=1, event="push" if n == 1 else "workflow_dispatch",
               display_title=q.TITLE, html_url=f"https://example.test/runs/{n}", path=q.WORKFLOW,
               head_sha=SHA, head_branch="dev", repository=dict(full_name=ci.REPO),
               head_repository=dict(full_name=ci.REPO), status="completed", conclusion="success",
               created_at=f"2026-01-01T0{n}:00:00Z", updated_at=f"2026-01-01T0{n}:15:00Z")
    return {**row, **changes}


def receipt(n):
    return dict(run=str(n), attempt="1", segments=["engine"], commit=SHA, files={})


class QualificationTests(unittest.TestCase):
    def test_pair_rejects_replays_retries_overlaps_and_intervening_failure(self):
        first, second = run(1), run(2)
        self.assertEqual(q.pair([run(0, conclusion="failure"), first, second]), (first, second))
        for bad in ([first], [first, first], [second, first], [first, run(2, run_attempt=2)],
                    [run(1, run_attempt=2), second], [first, run(2, created_at=first["created_at"])],
                    [first, run(2, status="queued", conclusion=None)], [first, run(2, conclusion="failure")],
                    [first, run(2, conclusion="cancelled"), run(3)]):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                q.pair(bad)

    def test_history_checks_source_and_never_drops_failed_full_runs(self):
        with patch.object(ci, "api") as api:
            api.return_value = dict(total_count=2, workflow_runs=[run(2, conclusion="failure"), run(1)])
            self.assertEqual([r["id"] for r in q.history(SHA)], [1, 2])
            for row in (run(1, head_branch="main"), run(1, head_sha="b"*40), run(1, event="pull_request"),
                        run(1, path="other.yml"), run(1, head_repository=dict(full_name="other/aegis"))):
                api.return_value = dict(total_count=1, workflow_runs=[row])
                with self.assertRaises(ValueError):
                    q.history(SHA)
            api.return_value = dict(total_count=2, workflow_runs=[run(1)])
            with self.assertRaisesRegex(ValueError, "Incomplete"):
                q.history(SHA)

    def test_job_status_attempt_and_check_ids_are_mandatory(self):
        with TemporaryDirectory() as tmp, patch.object(ci, "api") as api:
            root = Path(tmp)
            ids = {n: i for i, n in enumerate(q.parts(q.ALL, []), 1)}
            for name, job_id in ids.items():
                p = root / "segments" / name
                p.mkdir(parents=True)
                (p / "record.json").write_text(json.dumps({"check_run": str(job_id)}))
            ids["Swift engine"] = ids.pop("engine")
            for name in ["plan", "Portable checks", "Screenshot collection", "Release qualification and diagnostics"]:
                ids[name] = 100 + len(ids)
            jobs = [dict(id=i, name=n, status="completed", conclusion="success", run_attempt=1,
                         run_id=1, head_sha=SHA) for n, i in ids.items()]
            api.return_value = dict(total_count=len(jobs), jobs=jobs)
            q.verify_jobs(run(1), root)
            for changed in (dict(id=12345), dict(head_sha="b"*40), dict(conclusion="skipped"), dict(run_attempt=2),
                            dict(run_id=2), dict(conclusion="failure"), dict(name="missing")):
                api.return_value["jobs"] = [{**jobs[0], **changed}, *jobs[1:]]
                with self.subTest(changed=changed), self.assertRaises(ValueError):
                    q.verify_jobs(run(1), root)

    def test_reject_same_record_missing_second_and_superseded_records_before_archive(self):
        with TemporaryDirectory() as tmp, patch.object(package, "git", side_effect=[SHA, ""]), \
                patch.object(package, "validate", side_effect=[{"corpora": True}, receipt(1)]), \
                patch.object(package.subprocess, "run") as archive:
            folder = Path(tmp)
            (folder / "record.json").write_text("{}")
            with self.assertRaisesRegex(ValueError, "Missing native"):
                package.build(folder, folder)
            archive.assert_not_called()
        with patch.object(q, "require_dev"), patch.object(q, "history", return_value=[run(2), run(3)]), \
                patch.object(q, "obtain") as obtain:
            for records in [[receipt(1), receipt(1)], [receipt(1), receipt(2)], [receipt(3), receipt(2)]]:
                with self.assertRaises(ValueError):
                    q.verify_pair(SHA, records)
            obtain.assert_not_called()

    def test_consecutive_sources_rechecked_at_packaging(self):
        with patch.object(q, "require_dev"), patch.object(ci, "require_remote"), patch.object(q, "history") as history, \
                patch.object(q, "obtain", side_effect=lambda r: (None, receipt(r["id"]))):
            history.return_value = [run(1), run(2)]
            q.verify_pair(SHA, [receipt(1), receipt(2)])
            with self.assertRaisesRegex(ValueError, "disagrees"):
                q.verify_pair(SHA, [receipt(1), dict(receipt(2), files={"changed": "abc"})])
            history.side_effect = [[run(1), run(2)], [run(1), run(2), run(3)]]
            with self.assertRaisesRegex(ValueError, "history changed"):
                q.verify_pair(SHA, [receipt(1), receipt(2)])

    def test_cached_archives_bound_to_github_digest(self):
        with TemporaryDirectory() as tmp, patch.object(q, "ROOT", Path(tmp)), patch.object(ci, "api") as api, \
                patch.object(q, "validate", return_value=receipt(1)), patch.object(q, "verify_jobs"):
            name = f"apple-{SHA}-1"
            folder = Path(tmp) / "build" / "evidence" / "1"
            folder.mkdir(parents=True)
            archive = folder / (name + ".zip")
            with zipfile.ZipFile(archive, "w") as z:
                z.writestr("record.json", json.dumps(receipt(1)))
            item = dict(name=name, expired=False, workflow_run=dict(id=1, head_sha=SHA, head_branch="dev"),
                        size_in_bytes=archive.stat().st_size, digest="sha256:" + hashlib.sha256(archive.read_bytes()).hexdigest())
            api.return_value = dict(artifacts=[item])
            path, _ = q.obtain(run(1))
            (path / "record.json").write_text("{}")
            with self.assertRaisesRegex(ValueError, "differs"):
                q.obtain(run(1))
            archive.write_bytes(b"bad")
            with self.assertRaisesRegex(ValueError, "digest mismatch"):
                q.obtain(run(1))
            item["expired"] = True
            with self.assertRaisesRegex(ValueError, "expired"):
                q.obtain(run(1))

    def test_confirmation_is_single_and_on_dev_while_run_name_is_indexing(self):
        with TemporaryDirectory() as tmp, patch.object(q, "ROOT", Path(tmp)), patch.object(q, "require_dev"), \
                patch.object(ci, "api") as api, patch.object(ci, "gh", return_value=run(2)["html_url"]) as gh, \
                patch.object(q.time, "sleep"):
            (Path(tmp) / "build").mkdir()
            one = dict(total_count=1, workflow_runs=[run(1)])
            busy = dict(total_count=2, workflow_runs=[run(1), run(2, display_title="Verify", status="queued")])
            two = dict(total_count=2, workflow_runs=[run(1), run(2)])
            api.side_effect = [one, busy, two, one, two]
            self.assertEqual(q.confirm(SHA, run(1)), run(2))
            self.assertEqual(q.confirm(SHA, run(1)), run(2))
            gh.assert_called_once()
            self.assertEqual(gh.call_args.args[5:7], ("--ref", "dev"))
            self.assertIn("revision="+SHA, gh.call_args.args)

    def test_full_cycle_stops_before_dispatch_on_failure_and_resumes_completed_pair(self):
        with patch.object(q, "require_dev"), patch.object(q, "validate", return_value={"corpora": True}), \
                patch.object(q, "wait_for_history") as history, patch.object(q, "history") as current, \
                patch.object(ci, "wait_for_run") as wait, patch.object(q, "confirm") as confirm, \
                patch.object(q, "obtain", side_effect=lambda r: (r["id"], receipt(r["id"]))), \
                patch.object(package, "build") as build:
            history.return_value = current.return_value = [run(1)]
            wait.side_effect = ValueError("failed")
            with self.assertRaisesRegex(ValueError, "failed"):
                q.qualify(SHA)
            confirm.assert_not_called()
            build.assert_not_called()
            wait.side_effect = [run(1), run(2)]
            confirm.return_value = run(2)
            current.side_effect = [[run(1)], [run(1), run(2)]]
            q.qualify(SHA)
            confirm.assert_called_once_with(SHA, run(1))
            self.assertEqual(build.call_args.args[1:], (1, 2))
            current.side_effect = None
            history.return_value = current.return_value = [run(1), run(2)]
            wait.side_effect = [run(2)]
            q.qualify(SHA)
            confirm.assert_called_once()
            self.assertEqual(build.call_args.args[1:], (1, 2))

    def cycle(self, outcomes):
        """Drive qualify against a fake GitHub where each new full run takes the next outcome."""
        runs, sleeps = [], []

        def add():
            n = len(runs) + 1
            good = outcomes[n - 1] == "pass"
            runs.append(run(n, conclusion="success" if good else "failure"))
            return runs[-1]["html_url"]

        def wait(sha, title, run_id, attempts, branch, kind):
            self.assertEqual(attempts, 1)  # A rerun could never qualify.
            result = outcomes[run_id - 1]
            if result == "shortage":
                raise ci.AllocationFailure("No hosted runner.")
            if result != "pass":
                raise ValueError(result)
            return runs[run_id - 1]

        add()
        with TemporaryDirectory() as tmp, patch.object(q, "ROOT", Path(tmp)), patch.object(q, "require_dev"), \
                patch.object(q, "validate", return_value={"corpora": True}), \
                patch.object(q, "history", side_effect=lambda sha, indexing=False: list(runs)), \
                patch.object(ci, "wait_for_run", side_effect=wait), patch.object(ci, "gh", side_effect=lambda *a: add()), \
                patch.object(ci, "api", side_effect=lambda e: runs[int(e.split("/")[-1]) - 1]), \
                patch.object(ci, "backoff", side_effect=lambda n: n * 10 ** 10), \
                patch.object(q.time, "sleep", side_effect=sleeps.append), \
                patch.object(q, "obtain", side_effect=lambda r: (r["id"], receipt(r["id"]))), \
                patch.object(package, "build") as build:
            (Path(tmp) / "build").mkdir()
            error = None
            try:
                q.qualify(SHA)
            except ValueError as exc:
                error = str(exc)
        return len(runs), [round(s / 10 ** 10) for s in sleeps], error, build.call_args and build.call_args.args[1:]

    def test_shortage_earns_fresh_runs_and_still_needs_two_consecutive_passes(self):
        self.assertEqual(self.cycle(["shortage", "pass", "pass"]), (3, [1], None, (2, 3)))
        self.assertEqual(self.cycle(["pass", "shortage", "pass", "pass"]), (4, [1], None, (3, 4)))
        self.assertEqual(self.cycle(["pass", "pass"]), (2, [], None, (1, 2)))

    def test_shortage_budget_is_bounded_and_failed_tests_are_never_retried(self):
        runs, sleeps, error, built = self.cycle(["shortage"] * 9)
        self.assertEqual((runs, sleeps, built), (5, [1, 2, 3, 4], None))
        self.assertIn("Retry budget used after 5", error)
        for outcomes, count in ((["build or test failure", "pass", "pass"], 1),
                                (["pass", "build or test failure", "pass", "pass"], 2),
                                (["shortage", "build or test failure", "pass", "pass"], 2)):
            runs, _, error, built = self.cycle(outcomes)
            self.assertEqual((runs, error, built), (count, "build or test failure", None))


if __name__ == "__main__":
    unittest.main()
