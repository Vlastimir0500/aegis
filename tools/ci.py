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

REPO = "Vlastimir0500/aegis"
RUNNERS = ("xcode-27", "macos-26", "macos-26-intel")


def gh(*args):
    return subprocess.check_output(["gh", *map(str, args)], cwd=ROOT, encoding="utf8").strip()


def api(endpoint):
    return json.loads(gh("api", f"repos/{REPO}/{endpoint}"))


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
    if job["conclusion"] == "timed_out" or re.search(r"exceeded (?:the )?maximum execution time|job timed out", notes, re.I):
        return "timed out"
    if job["conclusion"] == "cancelled":
        return "cancelled"
    if not job.get("steps") and not job.get("runner_name") and "not acquired by runner" in notes.lower():
        return "allocation"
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
    return min(60 * 2 ** (attempt - 1), 240)


def matches(run, sha, title):
    return run["head_sha"] == sha and run["display_title"].strip() == title


def title_pending(run, sha, title):
    """Just after dispatch GitHub can report the bare workflow name before it
    evaluates run-name. Only that state is worth waiting for."""
    shown = run["display_title"].strip()
    return run["head_sha"] == sha and run["status"] != "completed" and shown in ("Verify", "Portable") and shown != title


def status(run):
    jobs = api(f"actions/runs/{run['id']}/jobs")["jobs"]
    if len(jobs) != 1:
        return "undetermined"
    job = jobs[0]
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
             if re.search(r"not acquired|error:|failed \(|^AUDIT |Error:|timed out", s, re.I)]
    if lines:
        print("\n".join(lines[-10:]))
    return classify(job, notes, log)


def download(run, kind):
    name = f"{kind}-{run['head_sha']}-{run['run_attempt']}"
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
        print("No current artifact for this attempt.")
        return
    folder = download(run, kind)
    if kind == "apple":
        print("Failing methods:", failed_cases(folder))
        print("Interrupted methods:", affected_cases(folder, interrupted=True))


def watch(sha, workflow, platforms, tests, runner, attempts, branch):
    apple = workflow == "verify.yml"
    title = f"Verify {runner} | {' '.join(platforms)} | {' '.join(tests) or 'all'}" if apple else "Portable"
    if apple:
        for d in set(platforms) & set(DEVICES):
            check(set(tests) <= set(names(d)), f"Unsupported tests for {d}")
        check(not tests or set(platforms) & set(DEVICES), "A named test requires a UI device")
    runs = api(f"actions/workflows/{workflow}/runs?head_sha={sha}&per_page=100")["workflow_runs"]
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
    deadline = time.monotonic() + 180 * 60
    last = None
    pending_attempt = 1
    while time.monotonic() < deadline:
        run = api(f"actions/runs/{run_id}")
        if title_pending(run, sha, title):
            time.sleep(10)
            continue
        check(matches(run, sha, title), "Wrong workflow inputs or revision")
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
            folder = download(run, "apple" if apple else "portable")
            if not apple or (not tests and runner == "xcode-27" and set(platforms) == {"engine", *DEVICES}):
                validate(folder, sha, "native" if apple else "portable")
            else:
                print("Diagnostic only. Cannot package this run.")
            return
        reason = status(run)
        attempt = run["run_attempt"]
        print("Classification:", reason, flush=True)
        if reason == "allocation" and attempt < attempts:
            time.sleep(backoff(attempt))
            require_remote(branch, sha)
            current = api(f"actions/runs/{run_id}")
            if current["run_attempt"] == attempt and current["status"] == "completed":
                gh("run", "rerun", run_id, "--repo", REPO, "--failed")
            pending_attempt = attempt + 1
            continue
        if reason not in ("allocation", "skipped"):
            recover(run, "apple" if apple else "portable")
        raise ValueError(f"{reason} on attempt {attempt}. No automatic application rerun.")
    raise TimeoutError(f"Watcher expired. Check run {run_id} before dispatching again.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--branch", help="Published branch to verify. Defaults to the current branch.")
    parser.add_argument("--portable", action="store_true")
    parser.add_argument("--platforms", nargs="+", choices=["engine", *DEVICES], default=["engine", *DEVICES])
    parser.add_argument("--tests", nargs="+", default=[])
    parser.add_argument("--failed-from", type=Path, help="Previous evidence folder, to rerun only failed UI methods on the new commit")
    parser.add_argument("--runner", choices=RUNNERS, default=RUNNERS[0])
    parser.add_argument("--attempts", type=int, choices=[1, 2, 3], default=3)
    args = parser.parse_args()
    sha = git("rev-parse", "HEAD")
    branch = args.branch or git("branch", "--show-current")
    check(not git("status", "--porcelain"), "Commit edits before verifying")
    if args.failed_from:
        broken = failed_cases(args.failed_from)
        check(broken and not args.portable and not args.tests, "No applicable failed UI cases")
        groups = {}
        for device, cases in broken.items():
            groups.setdefault(tuple(cases), []).append(device)
        for tests, devices in groups.items():
            watch(sha, "verify.yml", devices, tests, args.runner, args.attempts, branch)
    else:
        watch(sha, "portable.yml" if args.portable else "verify.yml", args.platforms, args.tests, args.runner, args.attempts, branch)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, TimeoutError, subprocess.CalledProcessError) as err:
        sys.exit(str(err))
