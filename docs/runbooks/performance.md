# Desktop responsiveness

Run these checks from the checkout inside Niri on the machine being measured.
Keep the output mode, power profile, foreground apps and cooling conditions
fixed. Alternate candidates and baseline for at least five rounds. Compare
median elapsed time across runs **and** the median of per-run p95 delays.
The probes measure timer overshoot and Niri socket round trips, not input lag.

## Local Nix builds

The fixture compiles 64 objects using the pinned toolchain. Use the same
derivations throughout a series. Prime dependencies outside the timed runs;
`--rebuild` also checks that the output hashes stay identical.

```bash
pkgs=$(nix eval --offline --raw ".#nixosConfigurations.$(hostname).pkgs.path")
mapfile -t drvs < <(nix-instantiate scripts/build-load.nix --arg pkgs "import $pkgs {}")
targets=("${drvs[@]/%/^*}")
nix build --no-link "${targets[@]}"
python3 scripts/perf.py --during sleep 4
python3 scripts/perf.py --during nix build --offline --no-link --rebuild "${targets[@]}"
```

To model a single large package, append `--arg jobs 1 --arg units 64` to
`nix-instantiate` and prime again. Test `--max-jobs` and `--cores` together:
the former bounds concurrent local derivations, the latter is a hint to
each builder. Neither limits unrelated builds or constrains every compiler.

For a foreground-sensitive one-off build, try `nix build --max-jobs 2
--cores "$(( $(nproc) * 7 / 16 ))" …` on machines with at least four CPUs.
Do not apply this globally: on the 16-thread Desktop, 2×7 cut wake p95 from
1.31 to 0.07 ms but took 3.03 instead of 2.43 s for four packages. Even
15 threads for one large package cost over 10% throughput. Keep separate
results for both shapes; the last partially occupied wave matters.

## Local Rust builds and foreground frame pacing

Use `bg-build cargo build …` inside the usual development shell. It excludes
one logical CPU with the highest advertised max frequency from this command
and its children. It respects existing affinity restrictions. It doesn't
reserve a whole physical core, change an existing process, or constrain
work handed off to the Nix daemon. Omit the prefix to use the default.

1. Compare equally cold or equally warm builds of the same revision. Use
   separate disposable target directories, never clean a shared Cargo target.
   Measure compilation separately from parallel test execution. Use
   `python3 /path/to/scripts/perf.py --during bg-build cargo build …`
   to capture desktop delays. For a different task already in progress,
   `--during sleep 10` samples the desktop without touching that task.
2. Open `scripts/frame-probe.html` in Helium, set the actual refresh rate
   from `niri msg outputs`, start the test during sustained compilation and
   keep the window visible. Compare callback p99 and the proportion of gaps
   above 1.5 refresh periods. This is a scrolling workload, not a GPU counter.
3. Check [Vulkan pacing](desktop-gpu.md#check-rendering-before-pinning-a-gpu)
   separately. In a real game use its benchmark or the same replay with
   MangoHud logging. Warm shaders first. Compare average FPS, 1% and 0.1%
   lows, p99 frame time and time above budget. Test the same VRR mode with
   no cap and one cap at a time; avoid stacking limiters. Use a temporary
   `nix shell ".#nixosConfigurations.$(hostname).pkgs.mangohud"` for native
   Vulkan clients. Test Gamescope separately, keeping resolution fixed.

## Acceptance checks

In another terminal, run `python3 scripts/perf.py --sensors --runs 60`
alongside the workload. Compare the same machine and power profile after
warm-up. CPU0 is one sampled clock, not the package average. GPU watts are
not system power. On battery, compare energy for equal work at the same
brightness and charge state. Missing readings are not zero. Check `pw-top`
for new errors on active streams.

For a release check, verify `bg-build nproc` gives one fewer CPU than
`nproc` in an unrestricted shell and never expands a restricted mask. Run
the workload with and without the prefix. Prefer the ordinary command if
throughput drops by more than 10% or foreground latency doesn't improve.
On a hybrid CPU the advertised max frequency is only a hint; retest there
instead of extrapolating desktop results.

For `nix build` use the separate jobs/cores experiment above. Changing
the scheduling policy of the submitting shell cannot set the affinity of
the daemon's workers. Avoid concurrent load generators when another build
is already running; label passive samples separately from paired runs.

## Repeatable game checks

Use the same race, scene, input, graphics settings and shader cache state for
both sides of each pair. A covered window can throttle even when GPU load is
low. For an isolated **rendering** check, run the following in Bash from the
checkout. This uses a disposable profile and never starts Steam. Set `logs`
to a fresh directory outside the checkout before running.

```bash
(
  set -eu
  [[ ${logs:-} = /* ]] || { echo "Set logs to a fresh absolute path" >&2; exit 2; }
  mkdir -m 700 "$logs"
  pkgs=".#nixosConfigurations.$(hostname).pkgs"
  gs=$(nix build --no-link --print-out-paths "$pkgs.gamescope^out")
  mh=$(nix build --no-link --print-out-paths "$pkgs.mangohud^out")
  stk=$(nix build --no-link --print-out-paths "$pkgs.supertuxkart^out")
  export HOME="$logs" XDG_CONFIG_HOME="$logs" XDG_DATA_HOME="$logs" XDG_CACHE_HOME="$logs"
  export ALSOFT_DRIVERS=null SDL_VIDEODRIVER=wayland
  export MANGOHUD_CONFIG="autostart_log=5,log_interval=0,log_duration=5,output_folder=$logs"
  cd "$logs"
  "$gs/bin/gamescope" --backend headless --expose-wayland \
    -w 1280 -h 720 -W 1280 -H 720 -r 100 -- \
    "$mh/bin/mangohud" "$stk/bin/supertuxkart" --windowed \
    --screensize=1280x720 --seed=123 --profile-time=12 \
    --track=lighthouse --numkarts=4 --race-now
)
```

Verify the renderer in the game log, and use the hidden per-frame CSV, not
the summary. Reject intervals outside the build, interrupted runs and short
logs. Pool valid frame times within each variant: FPS is 1000 divided by
mean frame time in ms; for lows, take the mean of the slowest 1% or 0.1%
(round sample count up) before dividing. Report the frame count: 0.1% lows
from a few thousand frames are sensitive to individual outliers.

Integrate power over the same work, not just the same number of seconds.
Label each energy domain separately. A GPU power sensor cannot establish
CPU or wall energy. To measure input-to-display latency, use a visible
interactive game and a high-speed camera capturing both the physical input
and first visible change. Headless FPS and IPC timings cannot substitute.

### Desktop reference (7800X3D, RX 9060 XT, LAVD)

Five alternating pairs used the race above with a fixed local Rust load
(64 objects, `make -j16`, 750 generated functions per object, rustc 1.100.1
at `-Copt-level=2`). Only the build used `bg-build`. Each side contributed
2,498 frames over five 5-second samples. Build time and GPU energy below
are per-build medians; frame statistics pool the five samples.

| Metric | Default | `bg-build` |
|---|---:|---:|
| Average FPS | 100.00 | 100.01 |
| 1% low FPS | 82.01 | 80.19 |
| 0.1% low FPS (3 frames) | 78.89 | 74.62 |
| Frame p99 (ms) | 11.83 | 11.98 |
| Frames over 15 ms | 0 | 0 |
| Build time (s) | 7.895 | 7.585 |
| GPU energy during build (J) | 196.85 | 198.09 |

Non-compiler CPU use differed (median 24.7% vs 21.0%), so don't infer
a build speedup. In five separate Vulkan cube pairs, median submission
p95 fell from 11.237 to 11.122 ms, still above the 10.5 ms target.
The race did not meet the goal of maintaining 1% lows. Keep the normal
build command for gaming. For desktop work, try the prefix if wake-up
delays matter: in a separate Rust test median wake p95 fell from 1.292
to 0.898 ms at a 2.3% build-time cost.
