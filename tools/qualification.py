"""Two distinct, consecutive green dev workflows are required for a release."""
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import time
import zipfile

import ci
from apple_plan import ALL, RUNNERS, parts
from evidence import ROOT, check, git, validate

TITLE = f"Verify {RUNNERS[0]} | {' '.join(ALL)} | all"
WORKFLOW = ".github/workflows/verify.yml"


def require_dev(sha):
    check(git("branch", "--show-current") == "dev" and git("rev-parse", "HEAD") == sha
          and not git("status", "--porcelain", "--untracked-files=all"), "Need clean dev at the tested revision")
    check(ci.gh("api", "user", "--jq", ".login"), "GitHub sign-in required")
    check(ci.gh("api", f"repos/{ci.REPO}", "--jq", ".visibility") == "public",
          "Only the public AEGIS repository is enabled for hosted qualification")
    ci.require_remote("dev", sha)


def history(sha, *, indexing=False):
    """Never filter on conclusion. Failures and cancellations break the sequence."""
    response = ci.api(f"actions/workflows/verify.yml/runs?branch=dev&head_sha={sha}&per_page=100")
    runs = response["workflow_runs"]
    check(len(runs) == response["total_count"], "Incomplete Verify history")
    full = []
    for r in runs:
        check(r["head_sha"] == sha and r["head_branch"] == "dev" and
              r["path"].split("@")[0] == WORKFLOW and r["event"] in ("push", "workflow_dispatch") and
              r["head_repository"]["full_name"] == r["repository"]["full_name"] == ci.REPO,
              "Unexpected GitHub verification origin")
        if indexing and ci.title_pending(r, sha, TITLE):
            return []
        if r["display_title"].strip() == TITLE:
            full.append(r)
        else:
            # A full matrix requested with re-ordered inputs also breaks a streak.
            label = r["display_title"].split("|")
            check(r["event"] != "push" and r["status"] == "completed" and len(label) == 3 and
                  not (label[0].strip() == "Verify xcode-27" and label[2].strip() == "all" and
                       set(label[1].split()) == set(ALL)), "Unresolved or noncanonical Verify run")
    return sorted(full, key=lambda r: r["run_number"])


def successful(run):
    return run["status"] == "completed" and run["conclusion"] == "success" and run["run_attempt"] == 1


def pair(runs):
    check(len(runs) >= 2 and all(successful(r) for r in runs[-2:]),
          "Require two consecutive successful full dev qualifications without reruns")
    first, second = runs[-2:]
    check(first["id"] != second["id"] and first["run_number"] < second["run_number"] and
          first["updated_at"] <= second["created_at"], "Repeated or overlapping qualifications")
    return first, second


def origin(record):
    return record["run"], record["attempt"]


def identity(run):
    return str(run["id"]), str(run["run_attempt"])


def verify_jobs(run, folder):
    response = ci.api(f"actions/runs/{run['id']}/attempts/1/jobs?per_page=100")
    jobs = response["jobs"]
    segments = parts(ALL, [])
    expected = {"plan", "Portable checks", "Screenshot collection", "Release qualification and diagnostics"}
    expected.update("Swift engine" if name == "engine" else name for name in segments)
    by_name = {job["name"]: job for job in jobs}
    check(set(by_name) == expected and len(jobs) == len(expected) == response["total_count"],
          "Incomplete or duplicated qualification jobs")
    for job in jobs:
        check(job["run_id"] == run["id"] and job["run_attempt"] == 1 and job["head_sha"] == run["head_sha"]
              and job["status"] == "completed" and job["conclusion"] == "success",
              f"Wrong attempt, failed or skipped job {job['name']}")
    for name in segments:
        record = json.loads((folder / "segments" / name / "record.json").read_bytes())
        job = by_name["Swift engine" if name == "engine" else name]
        check(str(job["id"]) == record["check_run"], f"Wrong GitHub job for {name}")


def archive(run):
    """Keep the compact combined ZIP and recheck it against GitHub's digest each time."""
    name = f"apple-{run['head_sha']}-1"
    artifacts = ci.api(f"actions/runs/{run['id']}/artifacts?per_page=100")["artifacts"]
    matches = [item for item in artifacts if item["name"] == name]
    check(len(matches) == 1 and not matches[0]["expired"], "Missing or expired qualification artifact")
    item = matches[0]
    owner = item["workflow_run"]
    check(owner["id"] == run["id"] and owner["head_sha"] == run["head_sha"] and
          owner["head_branch"] == "dev", "Artifact belongs to another workflow")
    root = ROOT / "build" / "evidence" / str(run["id"])
    root.mkdir(parents=True, exist_ok=True)
    target = root / (name + ".zip")
    with tempfile.TemporaryDirectory(dir=root) as temp:
        source = target
        if not target.exists():
            source = Path(temp) / target.name
            with source.open("wb") as stream:
                subprocess.run(["gh", "api", f"repos/{ci.REPO}/actions/artifacts/{item['id']}/zip"],
                               cwd=ROOT, stdout=stream, timeout=300, check=True)
        check(source.stat().st_size == item["size_in_bytes"] and
              "sha256:" + hashlib.sha256(source.read_bytes()).hexdigest() == item["digest"],
              f"GitHub artifact digest mismatch for run {run['id']}")
        if source != target:
            source.replace(target)
    return target


def obtain(run):
    check(successful(run), "A rerun or failed workflow cannot count towards release")
    sha = run["head_sha"]
    path = archive(run)
    folder = path.with_suffix("")
    with zipfile.ZipFile(path) as z:
        members = [m.filename for m in z.infolist() if not m.is_dir()]
        check(len(set(members)) == len(members) and all(
            (folder / name).resolve().is_relative_to(folder.resolve()) for name in z.namelist()),
            "Invalid qualification archive")
        if not folder.exists():
            with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
                staged = Path(tmp) / "native"
                z.extractall(staged)
                staged.rename(folder)
        record = validate(folder, sha, "native")
        check(record.get("segments") and origin(record) == identity(run),
              "Full segmented evidence must belong to this run and attempt")
        check(set(members) == set(record["files"]) | {"record.json"} and
              all(z.read(name) == (folder / name).read_bytes() for name in members),
              "Extracted evidence differs from GitHub")
    verify_jobs(run, folder)
    print("Verified full GitHub qualification", run["html_url"], folder, flush=True)
    return folder, record


def verify_pair(sha, records):
    check(len(records) == 2 and all(r.get("segments") for r in records) and
          records[0]["run"] != records[1]["run"], "Two distinct complete GitHub runs required")
    require_dev(sha)
    expected = [origin(r) for r in records]
    runs = pair(history(sha))
    check([identity(r) for r in runs] == expected, "Evidence is not the latest pair")
    for run, local in zip(runs, records):
        check(obtain(run)[1] == local, "Local evidence disagrees with GitHub")
    check([identity(r) for r in pair(history(sha))] == expected, "Qualification history changed")
    ci.require_remote("dev", sha)


def wait_for_history(sha, after=0):
    for _ in range(24):
        runs = history(sha, indexing=True)
        if runs and runs[-1]["run_number"] > after:
            return runs
        time.sleep(5)
    raise TimeoutError("No new full dev run visible. Check Actions before dispatching manually.")


def follow(sha, first, state, message):
    """A crash during dispatch cannot make a second launcher submit another run."""
    marker = ROOT / "build" / f"confirm-{sha}-{first['id']}.txt"
    require_dev(sha)
    current = history(sha)[-1]
    if identity(current) == identity(first):
        check(state(current), message)
        try:
            marker.touch(exist_ok=False)
        except FileExistsError:
            print("Next run previously requested. Looking for its run.", flush=True)
        else:
            response = ci.gh("workflow", "run", "verify.yml", "--repo", ci.REPO, "--ref", "dev",
                             "-f", f"revision={sha}", "-f", f"runner={RUNNERS[0]}",
                             "-f", "platforms=" + " ".join(ALL), "-f", "tests=")
            marker.write_text(response, encoding="utf8")
            print(response, flush=True)
    runs = wait_for_history(sha, first["run_number"])
    check(len(runs) >= 2 and identity(runs[-2]) == identity(first), "Intervening Verify run")
    match = re.search(r"/runs/(\d+)", marker.read_text(encoding="utf8")) if marker.exists() else None
    check(not match or int(match[1]) == runs[-1]["id"], "Wrong follow-up run")
    return runs[-1]


def confirm(sha, first):
    return follow(sha, first, successful, "First qualification no longer successful")


def unsuccessful(run):
    return run["status"] == "completed" and not successful(run)


def settle(sha, run):
    """Follow one full run. Only a confirmed runner shortage earns a fresh run.

    The unallocated run stays in the history and breaks any streak. The budget
    counts every unsuccessful full run on GitHub, so restarting cannot reset it.
    """
    while True:
        try:
            return ci.wait_for_run(sha, TITLE, run["id"], 1, "dev", "apple")
        except ci.AllocationFailure as shortage:
            lost = sum(map(unsuccessful, history(sha)))
            check(0 < lost <= len(ci.RETRY_MINUTES),
                  f"{shortage} Retry budget used after {lost} unsuccessful runs. Use another Apple host.")
            ended = datetime.fromisoformat(ci.api(f"actions/runs/{run['id']}")["updated_at"].replace("Z", "+00:00"))
            pause = ci.backoff(lost) - (datetime.now(timezone.utc) - ended).total_seconds()
            print(f"{shortage} Shortage {lost} of at most {len(ci.RETRY_MINUTES)} retries. "
                  f"Fresh run in {max(0, pause) / 60:.0f} minutes.", flush=True)
            time.sleep(max(0, pause))
            run = follow(sha, run, unsuccessful, "The unallocated run changed")


def qualify(sha):
    from package import build
    require_dev(sha)
    portable = ROOT / "build" / "portable"
    check(validate(portable, sha, "portable").get("corpora") is True, "Local replay required")
    # A missing runner earns a bounded number of fresh runs. A failed test stops
    # here. Neither a failed run nor a rerun can be one of the two full passes.
    observed = settle(sha, wait_for_history(sha)[-1])
    while True:
        obtain(observed)
        runs = history(sha)
        check(identity(runs[-1]) == identity(observed), "Verify history changed. Resume qualification.")
        if len(runs) >= 2 and successful(runs[-2]):
            break
        # A shortage between two passes breaks the sequence, so this can repeat
        # within the same retry budget.
        observed = settle(sha, confirm(sha, observed))
    first, second = (obtain(r)[0] for r in pair(runs))
    build(portable, first, second)
