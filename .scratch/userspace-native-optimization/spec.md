# Spec: Userspace `-march=native` optimization for a curated package set

Status: ready-for-agent

## Problem Statement

The owner has already compiled both hosts' kernels with `-march=native` (the kernel optimization policy, ADR-0001). That covers in-kernel compression — zram and btrfs both compress inside the kernel — but a set of CPU-bound userspace packages still runs nixpkgs' default `-O2` at the x86-64 baseline ISA. For those packages, every instruction-level win the CPUs support (AVX-2/FMA/BMI on Alder Lake, AVX-512 on Zen 5) is left on the table. The owner wants the same per-machine, self-built optimization policy extended to a curated set of userspace packages, without paying for whole-closure rebuilds or for packages that get nothing from it.

## Solution

A single per-package overlay rebuilds a curated set of CPU-bound userspace packages with `-O3 -march=native`. The set is declared in one place (a module option) so both the overlay and the flake check consume the same list. Each machine compiles its own copies — machine-specific and uncached, mirroring the self-built-kernel pattern. The scope is the compression libraries (`zstd`, `xz`, `lz4`, `brotli`) and media encoders (`ffmpeg`, `x264`, `x265`, `svt-av1`); `openssl` and `zlib` are deliberately excluded because they already dispatch hand-written assembly at runtime and their rebuild cascades through nearly the whole dependency graph. Flags are `-O3 -march=native` only — no LTO, no PGO. The rollout is staged: `zstd` ships first as a probe to measure the rebuild cascade and the real speedup before the list is widened.

## User Stories

1. As the owner, I want `zstd`, `xz`, `lz4`, and `brotli` rebuilt with `-O3 -march=native`, so that userspace compression (nix store operations, systemd journal, coredumps) uses the full ISA of each CPU instead of the x86-64 baseline.
2. As the owner, I want `ffmpeg`, `x264`, `x265`, and `svt-av1` rebuilt with `-O3 -march=native`, so that CPU-bound encode paths get any compiler-level gains that the runtime-dispatched assembly doesn't already cover.
3. As the owner, I want `openssl` and `zlib` left untouched, so that I don't trigger a near-whole-closure rebuild for packages whose hot paths are already hand-written assembly.
4. As the owner, I want the flags limited to `-O3 -march=native`, so that I get the compression wins without LTO's build-time cost and breakage risk.
5. As the owner, I want the optimized package list declared in exactly one place, so that the overlay and the check cannot drift apart.
6. As the owner, I want each host to compile its own copies, so that `-march=native` always reflects the build machine's CPU (never build the desktop's output on the ThinkPad).
7. As the owner, I want a single overlay expression shared by both hosts, so that there is one place to change the optimization policy.
8. As the owner, I want a flake check that fails if the declared package list diverges from the pinned allowlist, so that adding or removing a package requires a deliberate, reviewed change.
9. As the owner, I want a flake check that verifies each optimized package's evaluated derivation actually carries `-O3` and `-march=native`, so that a silent flag regression trips CI.
10. As the owner, I want the rollout staged behind a `zstd`-only probe, so that I can measure the rebuild cascade and the speedup before committing to the wider list.
11. As the owner, I want a dry-run measurement of how many derivations rebuild, so that I know the real blast radius before a multi-hour switch.
12. As the owner, I want a quick `zstd -b1` benchmark against the stock build, so that I have a signal that the optimization actually helps before widening.
13. As the owner, I want rollback to be as simple as dropping the overlay, so that a bad build never strands me.
14. As the owner, I want the change confined to userspace, so that the kernel policy (ADR-0001), SecureBoot, and the scx/BPF setup are untouched.
15. As a future maintainer, I want an ADR recording why these packages are `-march=native -O3` and uncached, so that the compile-time trade-off isn't mistaken for a mistake.
16. As a future maintainer, I want a domain glossary term for userspace optimization, so that the concept is unambiguous next to the existing kernel-policy terms.
17. As a future maintainer, I want the check to read the declared list from the module option rather than a hardcoded copy, so that widening the list is a one-line change.
18. As the owner, I want the evaluation of both NixOS configurations to stay green, so that typos or missing attributes surface before any build.
19. As the owner, I want to know that zram and btrfs compression are unaffected by this work, because those run in-kernel and were already covered by ADR-0001.
20. As the owner, I want the optimization to remain opt-out-by-deleting, so that a future `nixos-unstable` regression in one of these packages can be worked around by removing it from the list.

## Implementation Decisions

- The optimized-package list is promoted from an overlay-local `let` binding to a module option (mirroring the `securityExposure` pattern), so the overlay and the check share one source of truth.
- The overlay applies `overrideAttrs` to each listed package, appending `-O3` and `-march=native` to `NIX_CFLAGS_COMPILE`.
- `NIX_CFLAGS_COMPILE` is the correct channel because the compiler wrapper appends it after the package's own flags, so the `-O3` reliably overrides the default `-O2` (verified against the cc-wrapper).
- The flag set is fixed at `-O3 -march=native`; no LTO and no PGO.
- The list initializes to `["zstd"]` as the probe and widens to `["zstd" "xz" "lz4" "brotli" "ffmpeg" "x264" "x265" "svt-av1"]` only after the probe measures the cascade and the speedup.
- `openssl` and `zlib` are explicitly out of the list; both are runtime-assembly-dispatched and both sit at the base of the dependency graph.
- The `-march=native` literal evaluates identically on both hosts but compiles to machine-specific store paths; cross-host builds are forbidden by policy, matching the kernel.
- No flake input changes are required.

## Testing Decisions

- What makes a good test here: assert on the evaluated NixOS configuration, never on build internals — check the declared list and the flags that land in each package's derivation. Evaluation-only, so it stays fast and runs in `nix flake check --no-build`.
- The single seam is the flake's auto-registered `checks/` directory (one file per area), using the shared `runCheck`/`mkHostCheck` helpers.
- Prior art: the firewall/sysctl check (declared option vs computed config) and the docker check (pinned decision assertion) are the direct templates.
- The new check asserts (a) the declared list equals the pinned allowlist, and (b) each listed package's evaluated derivation carries `-O3` and `-march=native`.
- Probe protocol, run on a real host after committing: a `nix build --dry-run` of the system toplevel to count the cascade, a `nix build` of the overridden `zstd` followed by `zstd -b1` against the stock binary, and `nix flake check --no-build` for evaluation green.

## Out of Scope

- LTO, PGO, AutoFDO, or Propeller builds.
- `openssl` and `zlib` (deliberately excluded).
- Whole-closure rebuilds (the chaotic-nyx microarch set or a global `hostPlatform.gcc.arch` override).
- `x86-64-v3`/`v4` shareable targets; this policy is native and machine-specific.
- Browsers, Electron apps, and LibreOffice (rebuild cost dwarfs any gain).
- Any kernel, zram, or btrfs changes — already covered by ADR-0001.

## Further Notes

- Rebuild cost is recurring: these packages and their reverse dependencies have no binary cache, so every `nixos-unstable` update recompiles them locally.
- The probe's cascade measurement is the gate: `zstd`'s reverse dependencies (nix, systemd) represent the worst case, so its dry-run count is the number to judge before widening.
- New file visibility: the overlay module is an untracked file, so nix will not see it (and the shared config's import will error) until the change is committed and the bookmark moved.
- ADR-0005 and the `Userspace optimization` glossary term are already written and accompany this spec.
