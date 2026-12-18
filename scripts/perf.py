"""Run from the checkout: python3 scripts/perf.py [--runs 20] [--zshrc FILE]."""

import argparse
import math
import os
from pathlib import Path
import pty
import select
import statistics
import subprocess
import sys
import tempfile
import time


def report(label, values):
    tail = sorted(values)[math.ceil(len(values) * .95) - 1]
    print(f"{label:24} {statistics.median(values):9.2f} {tail:9.2f} {max(values):9.2f}", flush=True)


def measure(label, runs, operation):
    operation()  # Warm caches outside the sample.
    samples = []
    for _ in range(runs):
        start = time.monotonic()
        operation()
        samples.append((time.monotonic() - start) * 1000)
    report(label, samples)


def prompt(directory):
    start = time.monotonic()
    pid, fd = pty.fork()
    if not pid:
        os.chdir(Path.home())
        os.environ.update(ZDOTDIR=directory, TERM="xterm-256color")
        os.execlp("zsh", "zsh", "-i")
    deadline = time.monotonic() + 10
    data = b""
    try:
        # ZLE enables bracketed paste when the editor is ready.
        while b"\033[?2004h" not in data:
            if not select.select([fd], [], [], max(0, deadline - time.monotonic()))[0]:
                raise TimeoutError("ZLE did not start")
            data = data[-16:] + os.read(fd, 65536)
        return (time.monotonic() - start) * 1000
    finally:
        os.close(fd)
        os.waitpid(pid, 0)


def wake_latency():
    """Compare timer overshoot with and without a competing prewarm-like task."""
    allowed = os.sched_getaffinity(0)
    cpu = max(allowed)
    print(f"CPU {cpu}, 2 ms timer overshoot (ms): median, p95, max")

    def sample(label):
        delays = []
        for _ in range(500):
            start = time.monotonic()
            time.sleep(.002)
            delays.append((time.monotonic() - start) * 1000 - 2)
        report(label, delays)

    try:
        os.sched_setaffinity(0, {cpu})
        sample("Idle contender")
        # Inherit the probe's affinity. Bound the worker even if the probe exits.
        worker = """import os, time
os.nice(15)
end = time.monotonic() + 10
print("ready", flush=True)
while time.monotonic() < end:
    pass
"""
        with subprocess.Popen([sys.executable, "-c", worker], stdout=subprocess.PIPE) as proc:
            try:
                if proc.stdout.readline() != b"ready\n":
                    raise RuntimeError("CPU worker failed")
                sample("Nice 15 contender")
                if proc.poll() is not None:
                    raise RuntimeError("CPU worker ended early")
            finally:
                proc.terminate()
    finally:
        os.sched_setaffinity(0, allowed)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", type=int, default=20)
    parser.add_argument("--zshrc", type=Path, default=Path.home() / ".zshrc")
    parser.add_argument("--cpu", action="store_true", help="test one logical CPU under contention only")
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    host = os.uname().nodename
    print(host, os.uname().release, Path("/run/current-system").resolve().name)
    if args.cpu:
        wake_latency()
        return
    print(f"Warm runs: {args.runs}, ms          median       p95       max")
    with tempfile.TemporaryDirectory() as tmp:
        # Do not redirect the user's GPG agent to a disposable PTY or save history.
        rc = args.zshrc.resolve(strict=True)
        (Path(tmp) / ".zshrc").write_text(
            "gpg-connect-agent() { :; }\n" + rc.read_text() + "\nHISTFILE=/dev/null\n"
        )
        prompt(tmp)
        report("Zsh PTY (no GPG)", [prompt(tmp) for _ in range(args.runs)])
    target = f".#nixosConfigurations.{host}.config.system.build.toplevel"
    for label, cmd in [
        ("Starship (repo)", ["starship", "prompt"]),
        ("Nvim headless", ["nvim", "--headless", "-i", "NONE", "+qa!"]),
        ("Nix drv lookup", ["nix", "path-info", "--offline", "--no-warn-dirty", "--no-update-lock-file", "--derivation", target]),
        ("switch eval cache", ["python3", "modules/zsh/evaluate.py", "--offline"]),
    ]:
        measure(label, args.runs, lambda: subprocess.run(
            cmd, check=True, stdout=subprocess.DEVNULL
        ))


if __name__ == "__main__":
    main()
