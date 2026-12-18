"""Compare system schedulers under a local Rust build and a headless race."""
import argparse
import csv
import json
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
import tomllib

SCX = "/run/current-system/sw/bin/scxctl"
ROOT = Path("/sys/kernel/sched_ext")
PERF = Path(__file__).with_name("perf.py").resolve()
CASES = ["lavd-auto", "bpfland-auto", "lavd-gaming", "flash-auto", "native"]
FLASH = ["flash-auto", "flash-gaming", "flash-powersave"]


def check(case):
    state = (ROOT / "state").read_text().strip()
    if case == "native":
        return state == "disabled"
    if state != "enabled":
        return False
    name, mode = case.split("-")
    try:
        ops = (ROOT / "root/ops").read_text().lower()
    except FileNotFoundError:
        return False  # Detach raced the state read.
    current = subprocess.check_output([SCX, "get"], text=True, timeout=5).lower()
    return name in ops and f"running {name} in {mode} mode" in current


def select(case, base):
    if check(case):
        return
    if case == base:
        args = ["restore"]
    elif case == "native":
        args = ["stop"]
    else:
        name, mode = case.split("-")
        args = ["switch", "-s", name, "-m", mode]
    seq = (ROOT / "enable_seq").read_text()
    subprocess.run(["/run/wrappers/bin/sudo", SCX, *args], check=True)
    # The loader acknowledges the request before the old BPF program detaches.
    # A mode-only switch also needs a new attachment, even with identical ops.
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        time.sleep(.2)
        if (case == "native" or (ROOT / "enable_seq").read_text() != seq) and check(case):
            return
    raise SystemExit(f"Cannot verify {case} after 20s; check scxctl get and sched_ext/state")


def ticks():
    t = list(map(int, Path("/proc/stat").read_text().splitlines()[0].split()[1:9]))
    return sum(t), sum(t[3:5])


def quiet():
    a, b = ticks()
    consecutive = 0
    for _ in range(90):
        time.sleep(1)
        c, d = ticks()
        consecutive = consecutive + 1 if (d-b)/(c-a) >= .88 else 0
        if consecutive == 5:
            return
        a, b = c, d
    raise SystemExit("No quiet window in 90s; retry when idle")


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
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--compare", action="store_true", help="compare schedulers for five rounds")
    modes.add_argument("--flash", action="store_true", help="compare Flash modes in six balanced rounds")
    args = parser.parse_args()
    config = tomllib.loads(Path("/etc/scx_loader.toml").read_text())
    base = config["default_sched"].removeprefix("scx_") + "-" + config["default_mode"].lower()
    if not os.getuid() or base not in CASES or not check(base):
        parser.error(f"Run as a regular user with the configured default ({base}) active")
    tools = ("rustc", "make", "gamescope", "mangohud", "supertuxkart")
    missing = [tool for tool in tools if not shutil.which(tool)]
    if missing:
        parser.error(f"Missing: {', '.join(missing)}. Use the nix shell command in "
                     "docs/runbooks/scheduler-comparison.md")
    jobs = len(os.sched_getaffinity(0))
    print(os.uname().release, jobs, "jobs", subprocess.check_output(["rustc", "-V"], text=True))
    cases = FLASH if args.flash else CASES if args.compare else [base]
    orders = [cases[i:] + cases[:i] for i in range(len(cases))]
    if args.flash:
        orders += [order[::-1] for order in orders]
    total = len(orders) * len(cases)
    data = {k: [] for k in cases}
    if total > 1:
        checkpoint = Path(os.environ["XDG_RUNTIME_DIR"]) / "scheduler-bench.json"
        identity = [os.path.realpath("/run/current-system"), sorted(os.sched_getaffinity(0)),
                    *[os.path.realpath(shutil.which(t)) for t in tools]]
        if checkpoint.exists():
            saved = json.loads(checkpoint.read_text())
            if saved["identity"] != identity or list(saved["data"]) != cases:
                parser.error(f"Environment changed; move {checkpoint} aside to restart")
            data = saved["data"]
            print("Resuming:", sum(map(len, data.values())), "samples")
        subprocess.run(["/run/wrappers/bin/sudo", "-v"], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        prepare(folder, jobs)
        for i, order in enumerate(orders):
            for case in order:
                if len(data[case]) > i:
                    continue
                quiet()
                print("Round", i+1, case, flush=True)
                try:
                    select(case, base)
                    row, frames = race(folder, jobs)
                    if not check(case):
                        raise SystemExit("Scheduler changed; discard run")
                    data[case].append((row, frames))
                    if total > 1:
                        tmpfile = checkpoint.with_suffix(".tmp")
                        tmpfile.write_text(json.dumps({"identity": identity, "data": data}))
                        tmpfile.replace(checkpoint)
                        print(f"Saved {sum(map(len, data.values()))}/{total}", flush=True)
                finally:
                    if case != base:
                        select(base, base)
    print("scheduler runs median_s wake95_ms niri95_ms frames FPS low1 low0.1 p99_ms")
    for case, runs in data.items():
        g = sorted(x for _, frames in runs for x in frames)
        lows = [1000 / statistics.mean(g[-math.ceil(len(g)*q):]) for q in (1, .01, .001)]
        print(case, len(runs), *map(statistics.median, zip(*(r for r, _ in runs))),
              len(g), *(round(x, 3) for x in lows), g[math.ceil(.99*len(g))-1])
    if total > 1:
        checkpoint.unlink()


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    main()
