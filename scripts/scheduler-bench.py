"""Compare system schedulers under a local Rust build and a headless race."""
import argparse
import csv
import math
import os
from pathlib import Path
import shutil
import signal
import statistics
import subprocess
import sys
import tempfile
import time

SCX = "/run/current-system/sw/bin/scxctl"
ROOT = Path("/sys/kernel/sched_ext")
PERF = Path(__file__).with_name("perf.py").resolve()
BASE = "lavd-auto"
CASES = [BASE, "bpfland-auto", "lavd-gaming", "flash-auto", "native"]


def check(case):
    state = (ROOT / "state").read_text().strip()
    if case == "native":
        return state == "disabled"
    if state != "enabled":
        return False
    name, mode = case.split("-")
    ops = (ROOT / "root/ops").read_text().lower()
    current = subprocess.check_output([SCX, "get"], text=True, timeout=5).lower()
    return name in ops and f"running {name} in {mode} mode" in current


def select(case):
    if check(case):
        return
    if case == BASE:
        args = ["restore"]
    elif case == "native":
        args = ["stop"]
    else:
        name, mode = case.split("-")
        args = ["switch", "-s", name, "-m", mode]
    subprocess.run(["/run/wrappers/bin/sudo", SCX, *args], check=True)
    for _ in range(30):
        time.sleep(.1)
        if check(case):
            return
    raise SystemExit(f"Cannot verify {case}; check scxctl get and sched_ext/state")


def ticks():
    t = list(map(int, Path("/proc/stat").read_text().splitlines()[0].split()[1:9]))
    return sum(t), sum(t[3:5])


def quiet():
    a, b = ticks()
    for _ in range(5):
        time.sleep(1)
        c, d = ticks()
        if (d-b)/(c-a) < .88:
            raise SystemExit("External load above 12%; retry when idle")
        a, b = c, d


def prepare(folder, jobs):
    (folder / "probe.rs").write_text("".join(
        f'#[no_mangle] pub fn f{i}(mut x:u64,y:u64)->u64 {{for _ in 0..{20+i%27} '
        f'{{x=x.wrapping_mul({12345+i})^(x>>3)^y;}} x}}\n' for i in range(550)))
    objects = " ".join(f"{i}.o" for i in range(7 * jobs))
    (folder / "Makefile").write_text(
        f"all: {objects}\n%.o: probe.rs\n"
        "\trustc --crate-name probe --crate-type lib -Copt-level=2 --emit=obj $< -o $@\n")


def race(folder, jobs):
    scope = Path("/sys/fs/cgroup" + Path("/proc/self/cgroup").read_text().split("::")[1].strip())
    if not scope.name.startswith("scheduler-bench-"):
        raise SystemExit("Run in a dedicated scheduler-bench-*.scope (see runbook)")

    def snapshot():
        return (*ticks(), int((scope / "cpu.stat").read_text().split()[1]))

    def external(before):
        a, b, usage = before
        c, d, now = snapshot()
        own = (now - usage) * os.sysconf("SC_CLK_TCK") / 1e6
        pct = 100 * (1 - (d - b + own) / (c - a))
        print(f"External CPU {pct:.1f}%", flush=True)
        if pct > 12:
            raise SystemExit("External load above 12%; discard run")

    with tempfile.TemporaryDirectory(dir=folder) as home, tempfile.TemporaryFile() as log:
        env = dict(os.environ, HOME=home, XDG_CONFIG_HOME=home, XDG_DATA_HOME=home,
                   XDG_CACHE_HOME=home, ALSOFT_DRIVERS="null", SDL_VIDEODRIVER="wayland",
                   MANGOHUD_CONFIG=f"autostart_log=6,log_interval=0,log_duration=5,output_folder={home}")
        game = subprocess.Popen([
            "gamescope", "--backend", "headless", "--expose-wayland", "-w", "1280",
            "-h", "720", "-W", "1280", "-H", "720", "-r", "100", "--",
            "mangohud", "supertuxkart", "--windowed", "--screensize=1280x720",
            "--seed=123", "--profile-time=12", "--track=lighthouse", "--numkarts=4",
            "--race-now"], env=env, cwd=home, stdout=log, stderr=log, start_new_session=True)
        try:
            time.sleep(3.5)
            before = snapshot()
            time.sleep(2)
            external(before)
            if game.poll() is not None:
                raise SystemExit("Game exited before sampling")
            before = snapshot()
            start = time.time()
            output = subprocess.check_output([
                sys.executable, PERF, "--during", "make", "-rsB", f"-j{jobs}"],
                cwd=folder, text=True, env={k: v for k, v in os.environ.items()
                                           if k not in ("MAKEFLAGS", "MAKEFILES", "GNUMAKEFLAGS")})
            end = time.time()
            external(before)
            if game.wait(timeout=20):
                raise SystemExit("Game failed")
        finally:
            if game.poll() is None:
                os.killpg(game.pid, signal.SIGTERM)
                game.wait(timeout=5)
        log.seek(0)
        renderer = next((x for x in log.read().decode(errors="replace").splitlines()
                         if "OpenGL renderer:" in x), "")
        print(renderer, output, sep="\n", flush=True)
        if not renderer or "llvmpipe" in renderer.lower():
            raise SystemExit("Check the hardware renderer")
        path, = [p for p in Path(home).glob("*.csv") if not p.name.endswith("_summary.csv")]
        frames = [float(r["frametime"]) for r in csv.DictReader(path.read_text().splitlines()[2:])]
        if not (4900 < sum(frames) < 5100 and start + sum(frames)/1000 <= path.stat().st_mtime <= end):
            raise SystemExit("Invalid capture or build too short; discard this run")
        lines = output.splitlines()
        return [float(lines[1].split()[0][:-1]), *(float(x.split()[2]) for x in lines[-2:])], frames


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compare", action="store_true", help="switch system schedulers for five rounds")
    args = parser.parse_args()
    if not os.getuid() or not check(BASE):
        parser.error("Run as a regular user with LAVD Auto active")
    tools = ("rustc", "make", "gamescope", "mangohud", "supertuxkart")
    missing = [tool for tool in tools if not shutil.which(tool)]
    if missing:
        parser.error(f"Missing: {', '.join(missing)}. Use the nix shell command in "
                     "docs/runbooks/scheduler-comparison.md")
    jobs = len(os.sched_getaffinity(0))
    print(os.uname().release, jobs, "jobs", subprocess.check_output(["rustc", "-V"], text=True))
    if args.compare:
        subprocess.run(["/run/wrappers/bin/sudo", "-v"], check=True)
    cases = CASES if args.compare else [BASE]
    data = {k: [] for k in cases}
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        prepare(folder, jobs)
        for i in range(len(cases)):
            for case in cases[i:] + cases[:i]:
                quiet()
                print("Round", i+1, case, flush=True)
                try:
                    select(case)
                    row, frames = race(folder, jobs)
                    if not check(case):
                        raise SystemExit("Scheduler changed; discard run")
                    data[case].append((row, frames))
                finally:
                    if case != BASE:
                        select(BASE)
    print("scheduler runs median_s wake95_ms niri95_ms frames FPS low1 low0.1 p99_ms")
    for case, runs in data.items():
        g = sorted(x for _, frames in runs for x in frames)
        lows = [1000 / statistics.mean(g[-math.ceil(len(g)*q):]) for q in (1, .01, .001)]
        print(case, len(runs), *map(statistics.median, zip(*(r for r, _ in runs))),
              len(g), *(round(x, 3) for x in lows), g[math.ceil(.99*len(g))-1])


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    main()
