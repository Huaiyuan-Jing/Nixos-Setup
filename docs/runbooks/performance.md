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
