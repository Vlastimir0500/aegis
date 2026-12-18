"""Watch one SHA using gh, retry only confirmed allocation failures, fetch compact evidence."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
from urllib.parse import quote
from evidence import ROOT, DEVICES, check, git, manifest, names, validate
from apple_plan import ALL, RUNNERS, parts

REPO = "Vlastimir0500/aegis"
# Hosted macOS shortages in this repository lasted hours. Retrying within
# minutes met the same shortage, so these pauses are long and few.
RETRY_MINUTES = (30, 60, 120, 120)


class AllocationFailure(ValueError):
    """Every root failure was a confirmed missing hosted runner. Nothing was tested."""


def gh(*args):
    return subprocess.check_output(["gh", *map(str, args)], cwd=ROOT, encoding="utf8").strip()


def api(endpoint):
    """Read only. A dropped connection must not end a watch that lasts hours."""
    for pause in (5, 20, 60, None):
        try:
            return json.loads(gh("api", f"repos/{REPO}/{endpoint}"))
        except subprocess.CalledProcessError:
            if pause is None:
                raise
            time.sleep(pause)


def require_remote(branch, sha):
    check(branch and not branch.startswith("-"), "Select a branch with --branch when HEAD is detached")
    git("check-ref-format", f"refs/heads/{branch}")
    ref = api("git/ref/heads/" + quote(branch, safe="/"))
    check(ref["ref"] == "refs/heads/" + branch and ref["object"]["sha"] == sha,
          f"Push this exact commit to {branch} before dispatch or retry")


def classify(job, notes="", log=""):
    if job["conclusion"] == "success":
        return "passed"
    if job["conclusion"] == "skipped":
        return "skipped"
    # GitHub reports a job that never received a runner as cancelled. Its own
    # annotation, with no runner and no steps, separates that from a person cancelling.
    if (job["conclusion"] in ("cancelled", "failure") and not job.get("steps") and
            not job.get("runner_name") and "not acquired by runner" in notes.lower()):
        return "allocation"
    if job["conclusion"] == "timed_out" or re.search(r"exceeded (?:the )?maximum execution time|job timed out", notes, re.I):
        return "timed out"
    if job["conclusion"] == "cancelled":
        return "cancelled"
    if re.search(r"AEGIS_SIMULATOR_ERROR|TimeoutExpired:.*simctl", log, re.I):
        if re.search(r"Test Case .* failed|\.swift:\d+.*error:|^AUDIT \[", log, re.M):
            return "test and simulator failures"
        return "toolchain or simulator"
    if re.search(r"Test Case .* failed|\.swift:\d+.*error:|^AUDIT \[", log, re.M):
        return "build or test failure"
    if re.search(r"No available runtime|Unexpected Apple toolchain|unavailable destination|failed to boot", log, re.I):
        return "toolchain or simulator"
    return "undetermined"


def affected_cases(folder, *, interrupted=False):
    """Keep confirmed failures separate from unfinished tests in a partial artifact."""
    broken = {}
    for device in DEVICES:
        path = folder / (device + ".log")
        if path.exists():
            log = path.read_text(encoding="utf8", errors="replace")
            pending, failed = set(), set()
            for method, outcome in re.findall(r"Test Case '[^\n]+ (test\w+)\]' (started|passed|failed|skipped)", log):
                if outcome == "started":
                    pending.add(method)
                else:
                    pending.discard(method)
                    if outcome == "failed":
                        failed.add(method)
            methods = sorted(pending - failed if interrupted else failed)
            if methods:
                check(set(methods) <= set(names(device)), f"Obsolete test in {device} evidence")
                broken[device] = methods
    return broken


def failed_cases(folder):
    return affected_cases(folder)


def backoff(attempt):
    """Seconds to wait after the given number of allocation failures."""
    return 60 * RETRY_MINUTES[min(attempt, len(RETRY_MINUTES)) - 1]


def matches(run, sha, title):
    return run["head_sha"] == sha and run["display_title"].strip() == title


def title_pending(run, sha, title):
    """Just after dispatch GitHub can report the bare workflow name before it
    evaluates run-name. Only that state is worth waiting for."""
    shown = run["display_title"].strip()
    return run["head_sha"] == sha and run["status"] != "completed" and shown in ("Verify", "Portable") and shown != title


def status(run):
    jobs = api(f"actions/runs/{run['id']}/jobs")["jobs"]
    failed = [job for job in jobs if job["conclusion"] not in ("success", "skipped")]
    # Qualification deliberately fails whenever an upstream check fails.
    # Classify the root failures and include qualification if it failed alone.
    causes = [job for job in failed if job.get("name") != "Release qualification and diagnostics"]
    reasons = [job_status(job) for job in causes or failed]
    if reasons and set(reasons) == {"allocation"}:
        return "allocation"
    if "build or test failure" in reasons and "toolchain or simulator" in reasons:
        return "test and simulator failures"
    return next((r for r in reasons if r != "allocation"), "undetermined")


def job_status(job):
    print("Job:", job.get("name", job["id"]), job["conclusion"])
    try:
        notes = "\n".join(a["message"] for a in api(f"check-runs/{job['id']}/annotations"))
    except subprocess.CalledProcessError:
        print("Annotations unavailable. No allocation retry without confirmation.")
        notes = ""
    log = ""
    if job.get("steps") and job["conclusion"] != "success":
        flag = "--log" if job["conclusion"] in ("cancelled", "timed_out") else "--log-failed"
        try:
            log = gh("run", "view", "--repo", REPO, "--job", job["id"], flag)
        except subprocess.CalledProcessError:
            print("Job log unavailable. Checking uploaded artifacts.")
    lines = [s[-450:] for s in (notes + "\n" + log).splitlines()
             if re.search(r"not acquired|error:|failed \(|^AUDIT |Error:|timed out|AEGIS_SIMULATOR_ERROR", s, re.I)]
    if lines:
        print("\n".join(lines[-10:]))
    return classify(job, notes, log)


def download(run, kind, *, name=None):
    name = name or f"{kind}-{run['head_sha']}-{run['run_attempt']}"
    folder = ROOT / "build" / "evidence" / str(run["id"]) / name
    if (folder / "record.json").exists():
        record = json.loads((folder / "record.json").read_text(encoding="utf8"))
        check(record["commit"] == run["head_sha"] and record["files"] == manifest(folder),
              "Cached evidence mismatch. Start with an empty evidence directory.")
    else:
        # Cancelled jobs may have uploaded partial logs without record.json.
        # Never combine a fresh download with any earlier partial extraction.
        if folder.exists():
            folder = Path(tempfile.mkdtemp(prefix=name + "-", dir=folder.parent))
        gh("run", "download", run["id"], "--repo", REPO, "--name", name, "--dir", folder)
    print(f"Evidence: {folder}")
    return folder


def recover(run, kind):
    name = f"{kind}-{run['head_sha']}-{run['run_attempt']}"
    artifacts = api(f"actions/runs/{run['id']}/artifacts")["artifacts"]
    if not any(a["name"] == name and not a["expired"] for a in artifacts):
        prefix = f"native-{run['head_sha']}-{run['run_attempt']}-"
        raw = [a["name"] for a in artifacts if not a["expired"] and a["name"].startswith(prefix)
               and a["name"][len(prefix):] in parts(ALL, [])] if kind == "apple" else []
        if not raw:
            print("No current artifact for this attempt.")
        for item in raw:
            path = download(run, kind, name=item)
            print(item, "failed", failed_cases(path), "interrupted", affected_cases(path, interrupted=True))
        return
    folder = download(run, kind)
    if kind == "apple":
        print("Failing methods:", failed_cases(folder))
        print("Interrupted methods:", affected_cases(folder, interrupted=True))


def watch(sha, workflow, platforms, tests, runner, attempts, branch, *, dispatch=False):
    apple = workflow == "verify.yml"
    title = f"Verify {runner} | {' '.join(platforms)} | {' '.join(tests) or 'all'}" if apple else "Portable"
    if apple:
        parts(platforms, tests)
    endpoint = f"actions/workflows/{workflow}/runs?head_sha={sha}&per_page=100"
    runs = api(endpoint)["workflow_runs"]
    # A dev push triggers the full run. Never dispatch a duplicate during GitHub's indexing delay.
    auto = apple and branch == "dev" and tuple(platforms) == ALL and not tests and runner == RUNNERS[0]
    if auto and not dispatch and not any(matches(r, sha, title) for r in runs):
        require_remote(branch, sha)
        print("Waiting for the dev push workflow", sha, flush=True)
        for _ in range(12):
            time.sleep(5)
            runs = api(endpoint)["workflow_runs"]
            if any(matches(r, sha, title) for r in runs):
                break
        else:
            raise ValueError("No matching push run yet. Inspect Actions before using --dispatch.")
    active = [r for r in runs if r["status"] != "completed"]
    same = next((r for r in runs if matches(r, sha, title)), None)
    check(not active or (same and same in active), "Another verification is active for this commit")
    if same:
        run_id = same["id"]
        print("Reusing", same["html_url"])
    else:
        require_remote(branch, sha)
        args = ["workflow", "run", workflow, "--repo", REPO, "--ref", branch]
        if apple:
            args.extend(["-f", "revision="+sha, "-f", "runner="+runner, "-f", "platforms="+" ".join(platforms),
                         "-f", "tests="+" ".join(tests)])
        response = gh(*args)
        print(response, flush=True)
        match = re.search(r"/runs/(\d+)", response)
        if not match:
            time.sleep(8)
            runs = api(f"actions/workflows/{workflow}/runs?head_sha={sha}&per_page=100")["workflow_runs"]
            same = next((r for r in runs if matches(r, sha, title)), None)
            check(same, "Cannot identify dispatch. Check Actions before retrying.")
        run_id = int(match[1]) if match else same["id"]
    run = wait_for_run(sha, title, run_id, attempts, branch, "apple" if apple else "portable")
    folder = download(run, "apple" if apple else "portable")
    if not apple or (not tests and runner == "xcode-27" and set(platforms) == {"engine", *DEVICES}):
        receipt = validate(folder, sha, "native" if apple else "portable")
        if apple and "segments" in receipt:
            check((receipt["run"], receipt["attempt"]) == (str(run_id), str(run["run_attempt"])),
                  "Native download does not match the requested run and attempt")
    else:
        print("Diagnostic only. Cannot package this run.")


def wait_for_run(sha, title, run_id, attempts, branch, kind):
    """Monitor one run ID. Never restart an unsuccessful test to count a pass."""
    # Worst case for the job limits with at most two mobile or Mac jobs per stage.
    limit = 360 * 60
    deadline = time.monotonic() + limit
    last = None
    pending_attempt = 1
    while time.monotonic() < deadline:
        run = api(f"actions/runs/{run_id}")
        if title_pending(run, sha, title):
            time.sleep(10)
            continue
        check(run["id"] == run_id and matches(run, sha, title), "Wrong workflow ID, inputs or revision")
        if run["run_attempt"] < pending_attempt:
            time.sleep(15)
            continue
        state = (run["run_attempt"], run["status"], run["conclusion"])
        if state != last:
            print(run["html_url"], state, flush=True)
            last = state
        if run["status"] != "completed":
            time.sleep(45)
            continue
        if run["conclusion"] == "success":
            return run
        reason = status(run)
        attempt = run["run_attempt"]
        print("Classification:", reason, flush=True)
        if reason == "allocation" and attempt < attempts:
            time.sleep(backoff(attempt))
            require_remote(branch, sha)
            current = api(f"actions/runs/{run_id}")
            if current["run_attempt"] == attempt and current["status"] == "completed":
                # A new attempt cannot borrow successful native jobs from an earlier one.
                # Retry only a confirmed allocation failure, never a failed test.
                gh("run", "rerun", run_id, "--repo", REPO)
            pending_attempt = attempt + 1
            deadline = time.monotonic() + limit
            continue
        if reason != "skipped":
            recover(run, kind)
        if reason == "allocation":
            raise AllocationFailure(f"No hosted runner on attempt {attempt}. Nothing was tested by the missing jobs.")
        raise ValueError(f"{reason} on attempt {attempt}. No automatic application rerun.")
    raise TimeoutError(f"Watcher expired. Check run {run_id} before dispatching again.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--branch", help="Published branch to verify. Defaults to the current branch.")
    parser.add_argument("--portable", action="store_true")
    parser.add_argument("--qualify", action="store_true",
                        help="Verify two consecutive full dev runs and package only their exact SHA")
    parser.add_argument("--dispatch", action="store_true",
                        help="Allow manual dispatch if no matching dev push run exists")
    parser.add_argument("--platforms", nargs="+", choices=["engine", *DEVICES], default=["engine", *DEVICES])
    parser.add_argument("--tests", nargs="+", default=[])
    parser.add_argument("--failed-from", type=Path, help="Previous evidence folder, to rerun only failed UI methods on the new commit")
    parser.add_argument("--runner", choices=RUNNERS, default=RUNNERS[0])
    parser.add_argument("--attempts", type=int, choices=[1, 2, 3], default=3)
    args = parser.parse_args()
    sha = git("rev-parse", "HEAD")
    branch = args.branch or git("branch", "--show-current")
    check(not git("status", "--porcelain"), "Commit edits before verifying")
    if args.qualify:
        from qualification import qualify
        check(branch == "dev" and not (args.portable or args.dispatch or args.failed_from or args.tests)
              and tuple(args.platforms) == ALL and args.runner == RUNNERS[0],
              "Qualification requires the full dev matrix without filters")
        qualify(sha)
    elif args.failed_from:
        broken = failed_cases(args.failed_from)
        check(broken and not args.portable and not args.tests, "No applicable failed UI cases")
        groups = {}
        for device, cases in broken.items():
            groups.setdefault(tuple(cases), []).append(device)
        for tests, devices in groups.items():
            watch(sha, "verify.yml", devices, tests, args.runner, args.attempts, branch)
    else:
        watch(sha, "portable.yml" if args.portable else "verify.yml", args.platforms, args.tests, args.runner, args.attempts, branch, dispatch=args.dispatch)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, TimeoutError, subprocess.CalledProcessError) as err:
        sys.exit(str(err))
