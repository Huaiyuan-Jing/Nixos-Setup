"""Run from the checkout: python3 scripts/perf.py [--runs 20] [--zshrc FILE]."""

import argparse
import math
import os
from pathlib import Path
import pty
import select
import statistics
import subprocess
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", type=int, default=20)
    parser.add_argument("--zshrc", type=Path, default=Path.home() / ".zshrc")
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    host = os.uname().nodename
    print(host, os.uname().release, Path("/run/current-system").resolve().name)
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
