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
