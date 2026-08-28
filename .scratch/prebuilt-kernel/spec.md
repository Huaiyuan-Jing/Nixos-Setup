# Spec: Prebuilt cached cachyos kernels per host

Status: done

## Problem Statement

The kernel optimization policy (ADR-0001) has both hosts self-compile their kernels locally (`_processor_opt = "NATIVE"`, `-march=native`) through chaotic-nyx's `cachyOverride`. Every kernel version bump costs a full local recompile on each machine (desktop ~30 min, ThinkPad ~1–3 h), and each host's config may only be built on that host. The owner has decided that maintenance cost is no longer worth the march delta: switch both hosts back to chaotic-nyx's cached prebuilt kernels, each taking the highest-optimized prebuilt variant its CPU supports.

## Solution

One shared kernel module declares a `kernelVariant` option (enum of the cached variants, no default — every host must pick) and sets `boot.kernelPackages` straight to the chaotic attribute: no `cachyOverride`, no local compilation. Hosts set their variant in their own `default.nix`:

- desktop (Zen 5): `cachyos-lto-znver4` (ZEN4 march, highest cached AMD variant; znver4 binaries run on Zen 5)
- thinkpad (Alder Lake): `cachyos-lto` (generic clang ThinLTO; nyx caches no Intel march variant)

The `structured-config.nix` extra is deleted (the prebuilt configs already have `CONFIG_MODULES=y`). A flake check pins the decision: each host's kernel drvPath must equal the cached chaotic derivation for its declared variant, so re-introducing a local rebuild trips the check.

## User Stories

1. As the owner, I want kernel updates to be pure cache hits, so that I never wait hours for a local kernel compile again.
2. As the owner of the desktop (Zen 5), I want the highest cached AMD variant (znver4), so that I keep the best prebuilt tuning available without self-building.
3. As the owner of the ThinkPad (Alder Lake), I want the best prebuilt variant available for Intel (generic lto), so that I stop compiling for v3-less cache reality.
4. As the owner, I want scx/BPF to keep working, so that `DEBUG_INFO_BTF` and `SCHED_CLASS_EXT` must be on in the prebuilt configs.
5. As the owner, I want CPU mitigations and hardening untouched, so that this change is march-only.
6. As the owner, I want a check that fails if a local kernel rebuild sneaks back in, so that the prebuilt decision is enforced at evaluation time.
7. As a future maintainer, I want an ADR recording the reversal (superseding ADR-0001), so that the history of the trade-off is traceable.
8. As a future maintainer, I want docs (AGENTS.md, README, CONTEXT.md glossary, wizard scripts) updated, so that no stale NATIVE instructions survive.

## Implementation Decisions

- The module consumes `inputs.chaotic.legacyPackages.<system>.linuxPackages_<variant>` directly; `recurseForDerivations = false` kept on the set as before.
- `checks/07-kernel-cached.nix` compares `boot.kernelPackages.kernel.drvPath` against the chaotic attr's kernel drvPath for each host (flake `mkCheck` now passes `inputs`).
- Both prebuilt variants verified at the pinned chaotic revision: `CONFIG_DEBUG_INFO_BTF=y`, `CONFIG_SCHED_CLASS_EXT=y`, ThinLTO, mitigations on.
- ADR-0001 marked `superseded`; ADR-0006 records the new policy.

## Out of Scope

- znver5 / x86-64-v3-v4 prebuilt variants (none exist in chaotic-nyx; not upstream-controllable from this repo).
- Disabling mitigations, scheduler changes, userspace optimization.
- CI or remote builds.

## Further Notes

- Runtime witness per host: `xz -dc /proc/config.gz | grep CONFIG_X86_64_VERSION` — `ZEN4` on desktop, `1` (generic) on thinkpad.
- Reverting to NATIVE self-builds stays possible: the cachyOverride pattern is preserved in git history.
