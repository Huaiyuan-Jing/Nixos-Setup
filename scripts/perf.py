"""Run from the checkout: python3 scripts/perf.py [--runs 20] [--zshrc FILE]."""

import argparse
import math
import os
from pathlib import Path
import pty
import select
import socket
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


def under_load(command):
    """Sample Niri round trips and wake delay for the lifetime of a command."""
    def pressure():
        # PSI totals are in microseconds. Use the workload window, not avg10.
        return {kind: int(Path("/proc/pressure", kind).read_text().splitlines()[0].split("total=")[1])
                for kind in ("cpu", "memory", "io")}

    def counters():
        ticks = list(map(int, Path("/proc/stat").read_text().splitlines()[0].split()[1:9]))
        return sum(ticks), sum(ticks[3:5])

    with socket.socket(socket.AF_UNIX) as client, client.makefile("rb") as replies:
        client.settimeout(3)
        client.connect(os.environ["NIRI_SOCKET"])
        wake, ipc = [], []
        total, idle = counters()
        initial = pressure()
        start = time.monotonic()
        with subprocess.Popen(command) as proc:
            while proc.poll() is None:
                before = time.monotonic()
                time.sleep(.004)
                sent = time.monotonic()
                wake.append((sent - before) * 1000 - 4)
                client.sendall(b'"FocusedOutput"\n')
                if not replies.readline().startswith(b'{"Ok":'):
                    raise RuntimeError("Niri query failed")
                ipc.append((time.monotonic() - sent) * 1000)
            if proc.returncode:
                raise SystemExit(proc.returncode)
        elapsed = time.monotonic() - start
        end, rest = counters()
        if len(wake) < 100:
            raise SystemExit("Too few samples; choose a longer workload")
        busy = 100 * (1 - (rest - idle) / (end - total))
        print(f"{elapsed:.3f}s CPU {busy:.1f}% n={len(wake)}; median/p95/p99/max ms")
        print("PSI some:", *(f"{k}={(v-initial[k]) / elapsed / 10000:.1f}%"
                             for k, v in pressure().items()))
        for label, values in [("wake", wake), ("niri", ipc)]:
            values.sort()
            print(label, *(f"{values[math.ceil(len(values)*q)-1]:.3f}" for q in (.5, .95, .99, 1)))


def battery_watts(battery):
    power = battery / "power_now"
    if power.exists():
        return int(power.read_text()) / 1e6
    # Some batteries expose only microamps and microvolts.
    return int((battery / "current_now").read_text()) * int((battery / "voltage_now").read_text()) / 1e12


def sensors(samples):
    """Sample separately from latency probes: reading sensors can block."""
    files = {}
    for sensor in sorted(Path("/sys/class/hwmon").glob("hwmon*")):
        name = (sensor / "name").read_text().strip()
        if name in ("k10temp", "coretemp"):
            files[f"{name}-{sensor.name}°C"] = (sensor / "temp1_input", 1000)
        if name in ("amdgpu", "xe", "i915"):
            for path in sensor.glob("power*_average"):
                files[f"{name}-{sensor.name}-{path.stem}W"] = (path, 1_000_000)
    batteries = sorted(Path("/sys/class/power_supply").glob("BAT*"))
    throttle = Path("/sys/devices/system/cpu/cpu0/thermal_throttle/package_throttle_count")
    if throttle.exists():
        files["cpu0-package-throttle-count"] = (throttle, 1)
    files["cpu0-MHz"] = (Path("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq"), 1000)
    print("elapsed_s", *files, *(f"{b.name}-status {b.name}W" for b in batteries), flush=True)
    start = time.monotonic()
    for i in range(samples):
        time.sleep(max(0, start + i - time.monotonic()))
        row = []
        for path, scale in files.values():
            try:
                row.append(path.read_text().strip() if scale == 1 else f"{int(path.read_text()) / scale:.1f}")
            except (OSError, ValueError):
                row.append("-")
        for battery in batteries:
            try:
                status = (battery / "status").read_text().strip().replace(" ", "_")
                row.extend([status, f"{battery_watts(battery):.2f}"])
            except (OSError, ValueError):
                row.extend(["-", "-"])
        print(f"{time.monotonic()-start:.1f}", *row, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", type=int, default=20)
    parser.add_argument("--zshrc", type=Path, default=Path.home() / ".zshrc")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--cpu", action="store_true", help="test one logical CPU under contention only")
    mode.add_argument("--during", nargs=argparse.REMAINDER, help="measure the desktop while running COMMAND ...")
    mode.add_argument("--sensors", action="store_true", help="sample temperatures, clocks and available power at 1 Hz")
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    host = os.uname().nodename
    print(host, os.uname().release, Path("/run/current-system").resolve().name)
    if args.sensors:
        sensors(args.runs)
        return
    if args.during is not None:
        if not args.during:
            parser.error("--during needs a command")
        under_load(args.during)
        return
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
