"""Deterministic, non-overlapping test selection for one Apple workflow attempt."""
import json
import os
from evidence import DEVICES, check, git, names

ALL = ("engine", *DEVICES)
RUNNERS = ("xcode-27", "macos-26", "macos-26-intel")
FOCUS = {
    "mac": {"testStoryEndsWithoutHelpForSomeoneWhoManagesAlone", "testProtectionFromCheckToSomeoneToAsk"},
    "iphone": {"testDarkAppearance", "testAuditMessageResultsAndEmptyProgress", "testAuditProtection",
               "testLargestTextStillWorks", "testLandscape"},
    "ipad": {"testAuditLauncherBeforeHelp", "testAuditProtection", "testDarkAppearance",
             "testLargestTextStillWorks", "testLandscape", "testAuditMessageResultsAndEmptyProgress"},
}


def parts(platforms, tests):
    """Each device gets a short regression set first. Named diagnostics run only those methods."""
    check(platforms and set(platforms) <= set(ALL) and len(set(platforms)) == len(platforms), "Invalid platforms")
    check(len(tests) == len(set(tests)) and (not tests or set(platforms) & set(DEVICES)), "Invalid test filter")
    jobs = {"engine": []} if "engine" in platforms else {}
    for d in DEVICES:
        if d not in platforms:
            continue
        expected = set(names(d))
        check(set(tests) <= expected, f"Unsupported tests for {d}")
        if tests:
            jobs["focus-" + d] = sorted(tests)
            continue
        first = FOCUS[d]
        check(first <= expected, f"Missing regression on {d}")
        remaining = expected - first
        audits = {name for name in remaining if name.startswith("testAudit") or
                  name in ("testDarkAppearance", "testLargestTextStillWorks", "testLandscape")}
        jobs["focus-" + d] = sorted(first)
        jobs["ui-" + d] = sorted(remaining - audits)
        jobs["audit-" + d] = sorted(audits)
        check(jobs["ui-" + d] and jobs["audit-" + d], f"Empty UI or audit set on {d}")
    return jobs


def inputs():
    sha = git("rev-parse", "HEAD")
    check(sha == os.environ["GITHUB_SHA"] and os.getenv("REQUESTED_SHA", "") in ("", sha),
          "Workflow revision disagrees with checkout")
    check(os.environ["RUNNER_LABEL"] in RUNNERS, "Unknown runner")
    platforms = os.environ["PLATFORMS"].split()
    tests = os.environ["TESTS"].split()
    jobs = parts(platforms, tests)
    full = not tests and set(platforms) == set(ALL) and os.environ["RUNNER_LABEL"] == "xcode-27"
    return sha, platforms, tests, jobs, full


if __name__ == "__main__":
    sha, platforms, tests, jobs, full = inputs()
    print(sha, json.dumps(jobs, indent=2))
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf8") as outputs:
        print("full=" + json.dumps(full), file=outputs)
        print("engine=" + json.dumps("engine" in jobs), file=outputs)
        for group in ("focus", "ui", "audit"):
            print(group + "=" + json.dumps([key for key in jobs if key.startswith(group + "-")],
                                            separators=(",", ":")), file=outputs)
