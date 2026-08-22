# Spec: Native-optimized cachyos kernels on all devices

Status: ready-for-agent

## Problem Statement

The user wants both of their machines (ThinkPad laptop and desktop PC) to run kernels compiled at the maximum optimization level each CPU supports. Today that is not the case:

- The ThinkPad (Intel i5-1245U, Alder Lake) runs the prebuilt `cachyos-lto` kernel. The chaotic-nyx packaging applies no `-march` edit when the processor-opt variable is empty, so this kernel is actually compiled at the x86-64 baseline ISA (verified against nyx `prepare.nix` and the upstream CachyOS config), not v3 or native.
- The desktop (Ryzen 9900X, Zen 5) runs the prebuilt `cachyos-lto-znver4` kernel — Zen 4 tuning, one microarchitecture generation behind its CPU.
- The chaotic-nyx build farm caches no variant above znver4 (no znver5, no v4, no AutoFDO builds at the pinned rev or at HEAD), so reaching maximum ISA tuning requires locally compiled kernels.

## Solution

One shared kernel policy for both machines: a cachyos-lto kernel overridden through chaotic-nyx's `cachyOverride` hook with the processor-opt set to NATIVE, i.e. kernel option X86_NATIVE_CPU (`-march=native`). Each machine compiles its kernel locally; the binaries are machine-specific and uncached. The override keeps ThinLTO, `-O3`, the CachyOS BORE scheduler, and sched_ext support intact, and leaves CPU mitigations and hardening untouched.

## User Stories

1. As the owner of the ThinkPad, I want its kernel compiled with `-march=native` (Alder Lake tuning), so that the kernel uses every ISA extension my CPU supports instead of the current baseline x86-64 build.
2. As the owner of the desktop, I want its kernel compiled with `-march=native` on my Zen 5 9900X, so that the kernel gets Zen 5-class tuning and AVX-512 instead of Zen 4 tuning.
3. As the owner, I want ThinLTO and `-O3` to remain enabled on both kernels, so that existing link/compile optimizations are preserved.
4. As the owner, I want the BORE scheduler and sched_ext support to remain enabled, so that my scx service and its BPF schedulers keep working.
5. As the owner, I want CPU mitigations and hardening options left at their defaults, so that I don't trade security for speed (SecureBoot, YubiKey, and tailscale are in use).
6. As the owner, I want a single shared kernel module to drive both hosts, so that the policy is consistent across devices and follows the repo's module conventions.
7. As the owner, I want the hostname-based kernel selection removed from the shared system config, so that kernel choice lives in one dedicated module.
8. As the owner, I want the CachyOS build variables (HZ, preemption, LTO mode, etc.) read from the pinned chaotic flake input at evaluation time, so that a `nix flake update` automatically tracks nyx's current values.
9. As the owner, I want unneeded kernel-module packages (ZFS, lkrg, drbd, system76-power/scheduler, perf) skipped during local builds, so that build time isn't wasted on modules I don't use.
10. As the owner, I want a committed minimal structured-config file wired into the override, so that the stock nixified config (which pins the generic CPU) cannot override the NATIVE march edit while the kernel still gets its module output.
11. As the owner, I want kernel debug info (including BTF) to remain enabled, so that scx/BPF continues to work.
12. As the owner, I want old boot generations to remain available and signed, so that I can roll back if the new kernel misbehaves.
13. As the owner, I want each host's config built only on that host, so that `-march=native` always reflects the correct CPU (never build the desktop's config on the ThinkPad).
14. As the owner, I want fast evaluation-level checks that fail before a multi-hour build, so that typos or missing attrs surface early.
15. As the owner, I want a runtime verification step after boot (checking the running kernel config for X86_NATIVE_CPU), so that I can confirm the march actually took effect.
16. As the owner, I want documented deployment steps for both machines (pull repo, build, boot, verify), so that the process is reproducible.
17. As a future maintainer, I want a domain glossary defining "kernel optimization policy", "march target", "cachyOverride", and "self-built kernel", so that these terms are unambiguous in the repo.
18. As a future maintainer, I want an ADR recording why the kernels are uncached self-builds, so that the compile-time trade-off isn't mistaken for a configuration mistake.
19. As a future maintainer, I want the repo-level agent guide updated to reflect the new module structure, so that the layout documentation stays accurate.
20. As the owner, I want the two hosts to share one kernel derivation expression, so that there is exactly one place to change kernel policy.

## Implementation Decisions

- Kernel selection moves to a single new module dedicated to the kernel (imported from the shared system config module), replacing the current hostname-based if/else.
- The kernel package is `linuxPackages_cachyos-lto` from the chaotic flake input's legacy packages, rebuilt through its `cachyOverride` hook.
- The build-vars set is the `cachyos-lto` vars JSON read out of the pinned chaotic flake input at evaluation time, with the single override `_processor_opt = "NATIVE"` (which nyx's prepare step turns into enabling X86_NATIVE_CPU and disabling the generic CPU option).
- The structured config passed to the kernel build is a minimal set (just the MODULES and RUST symbols, matching the generated config) supplied by a small committed file. It cannot be empty: nixpkgs buildLinux derives the kernel's module output and Rust build wiring from the structured config alone, and an empty set makes the kernel build without its module tree, which breaks the initrd's module closure. It also must not contain the stock march symbols, because those would override the NATIVE edit.
- The package-set extender from the shipped znver4 variant is reused so unreferenced module packages are not built locally.
- Debug info is NOT disabled (the `withoutDebug` toggle also removes BTF, which scx/BPF requires).
- CPU mitigations and hardening settings are not modified.
- The scx service, the fq/BBR sysctls, zram/zswap settings, and the lanzaboote SecureBoot setup are unchanged.
- Both hosts evaluate the same kernel derivation; each machine compiles it natively and locally. NATIVE is machine-specific, so cross-host builds are forbidden by policy.
- Documentation: a root-level domain glossary is created with the terms above, and one ADR records the kernel optimization policy (self-built NATIVE cachyos-lto, uncached, per-CPU tuning, mitigation-preserving). The agent guide's directory-structure section is updated for the new module.
- No flake input changes are required; chaotic-nyx is already an input.

## Testing Decisions

- What makes a good test here: assert on the evaluated NixOS configuration, never on build internals — check that the kernel package for each host resolves, that the NATIVE processor-opt is applied, and that the package-set extender is present. These checks are fast (evaluation only) and are the highest seam available.
- The single seam is the `boot.kernelPackages` NixOS option, set in one shared module and consumed identically by both hosts. No other part of the config changes.
- Prior art: the repo has no existing test suite; the closest convention is the documented practice of `nix eval` / build-only checks before switching configs.
- Smoke test: a full `nixos-rebuild build` on the ThinkPad (hours, saturates the CPU) proves the override compiles end to end; the same build must be repeated on the desktop itself. No switching until the owner chooses.
- Post-boot verification on each machine: read the running kernel config (IKCONFIG_PROC is enabled in the cachyos config) and confirm X86_NATIVE_CPU is set.

## Out of Scope

- AutoFDO, Propeller, or other PGO-based builds.
- Prebuilt znver5 / x86-64-v4 variants (none exist in chaotic-nyx; not upstream-controllable from this repo).
- Disabling CPU mitigations or other hardening trade-offs.
- Additional kernel command-line or sysctl tuning beyond what's already configured.
- Changing the scheduler away from BORE/sched_ext.
- CI or remote builds for kernel compilation.
- Syncing this repository between machines via Syncthing.

## Further Notes

- Cost per kernel version bump (on any flake update that advances the cachyos manifest): roughly 30 minutes on the desktop, 1–2 hours on the ThinkPad.
- The desktop's rebuild must be run on the desktop; building the desktop config on the ThinkPad would produce a kernel tuned for the wrong CPU.
- The vars-JSON path inside the chaotic input must keep existing across nyx updates; if nyx relocates it, the flake update fails loudly — acceptable since updates are manual.
- Rollback: lanzaboote keeps 10 signed generations, so previous kernels remain bootable.
- Side-effect fix: the ThinkPad's current kernel is baseline x86-64 (not v3) because nyx skips the march edit when the processor-opt is empty; this change corrects that as well.
