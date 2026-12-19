"""Sample the simulator processes while an accessibility request is stalled.

XCTest reports error -56 without saying which process stopped. The app's own log
shows that it answered within a second each time. Only a stack sample taken during
the stall can show what the test daemon was waiting for. Sampling never changes a
test result, and a sample is diagnostic evidence only.
"""
from pathlib import Path
import re
import subprocess
import threading
import time

NORMAL = 6.0  # Completed requests took 0.4 to 2.6 s for contrast and up to 10.2 s in all.
LIMIT = {"contrast": NORMAL, "remaining": 12.0, "dynamicType": 14.0, "all": 14.0}
MARK = re.compile(rb"^AEGIS_AX_(BEGIN|END|TIMEOUT) \[([^\]\r\n]+)\]", re.M)
TARGETS = re.compile(r"/AEGIS\.app/AEGIS$|AEGISUITests-Runner$|/testmanagerd$|/backboardd$|/SpringBoard$")


def pending(data):
    """The request that has begun and has neither ended nor been reported as expired."""
    last = None
    for kind, key in MARK.findall(data):
        last = key.decode("utf8", "replace") if kind == b"BEGIN" else None
    return last


def allowance(key):
    return LIMIT.get(key.rsplit(" ", 1)[-1], LIMIT["all"])


def processes(listing):
    """Only processes of the simulator, the runner and the app. Never host daemons."""
    found = []
    for line in listing.splitlines():
        match = re.match(r"\s*(\d+)\s+(?:[\d.]+\s+)?(/.+?)\s*$", line)
        if match and TARGETS.search(match[2]) and ("Simulator" in match[2] or "simruntime" in match[2]):
            found.append((int(match[1]), match[2].rsplit("/", 1)[-1]))
    return found


class StallSampler:
    def __init__(self, log, out, device, *, limit=4, clock=time.monotonic, run=subprocess.run):
        self.log, self.out, self.device = Path(log), Path(out), device
        self.limit, self.clock, self.run = limit, clock, run
        self.count, self.active, self.since, self.sampled = 0, None, 0.0, False
        self.done = threading.Event()
        self.thread = threading.Thread(target=self.watch, daemon=True)

    def __enter__(self):
        self.thread.start()
        return self

    def __exit__(self, *_):
        self.done.set()
        self.thread.join(60)

    def step(self, data):
        key = pending(data)
        if key != self.active:
            self.active, self.since, self.sampled = key, self.clock(), False
        elif key and not self.sampled and self.count < self.limit and self.clock() - self.since > allowance(key):
            self.sampled = True
            self.count += 1
            self.capture(key)

    def capture(self, key):
        path = self.out / f"{self.device}-stall-{self.count}.txt"
        with path.open("w", encoding="utf8") as report:
            print(f"AEGIS_STALL [{key}] device={self.device} waited={self.clock() - self.since:.1f}s", file=report, flush=True)
            try:
                # 50433152601: the process list itself took over 10 s on a starved host.
                listing = self.run(["ps", "-Aro", "pid=,pcpu=,comm="], capture_output=True, text=True, timeout=30).stdout
                print("Busiest processes\n" + "\n".join(listing.splitlines()[:12]), file=report, flush=True)
                for pid, name in processes(listing):
                    print(f"\n===== {name} {pid}", file=report, flush=True)
                    # 50437903792: one second of sampling took over 12 s on a busy host.
                    self.run(["sudo", "-n", "sample", str(pid), "1", "-mayDie"], stdin=subprocess.DEVNULL,
                             stdout=report, stderr=subprocess.STDOUT, timeout=45)
            except (OSError, subprocess.SubprocessError) as error:
                print("Sampling unavailable:", error, file=report)

    def watch(self):
        while not self.done.wait(0.5):
            try:
                with self.log.open("rb") as stream:
                    stream.seek(max(0, self.log.stat().st_size - 65536))
                    self.step(stream.read())
            except OSError:
                continue
