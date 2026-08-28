---
status: accepted
supersedes: 0001
---

# Kernel policy: prebuilt cached cachyos variants, per host

ADR-0001 established self-built NATIVE (`-march=native`) cachyos-lto kernels, accepting a local recompile on every kernel version bump. This ADR reverses that: the compile cost (desktop ~30 min, ThinkPad ~1–3 h, twice per bump) stopped being worth the march delta, so both hosts now consume chaotic-nyx's cached binaries directly, each with the highest-optimized prebuilt variant its CPU supports:

- **Desktop (Zen 5 9900X):** `linuxPackages_cachyos-lto-znver4` — ZEN4 march, the highest cached AMD variant. nyx caches no znver5 variant; znver4 binaries run on Zen 5.
- **ThinkPad (Alder Lake):** `linuxPackages_cachyos-lto` — the generic clang ThinLTO build. nyx caches no Intel march variant (v3/v4), so the baseline x86-64 build is the best prebuilt available.

Both variants were verified against nyx's config-nix at the pinned revision to keep `CONFIG_DEBUG_INFO_BTF=y` (+ `DEBUG_INFO_BTF_MODULES`), `CONFIG_SCHED_CLASS_EXT=y`, BORE, ThinLTO, `-O3`, and CPU mitigations — so scx/BPF keeps working and security posture is unchanged. Chaotic's site lists `lto-znver4` as "for AMD's Zen4 or superior" and warns that not all variants have kernel modules precompiled; verified by actual cache fetches that both `cachyos-lto` and `cachyos-lto-znver4` ship kernel and modules from nyx-cache. (The generic-march overrides — `GENERIC_V2/V3/V4`, `ZEN4` via `cachyOverride` — are explicitly uncached upstream, which is why nothing above baseline exists for Intel.)

The shared kernel module (`modules/kernel/kernel.nix`) now declares a `kernelVariant` option (an enum of the cached variants, no default — every host must pick) and sets `boot.kernelPackages` to the chaotic attribute directly, with `recurseForDerivations = false` as before. Hosts set their variant in their own `default.nix`. The `structured-config.nix` extra (`CONFIG_MODULES=y`) is deleted; the prebuilt configs already have modules. `checks/07-kernel-cached.nix` pins the decision: each host's kernel derivation must be identical (same drvPath) to the cached chaotic derivation for its declared variant, so re-introducing a local override (e.g., NATIVE rebuild) trips the check.

Consequences: kernel updates are pure cache hits — no local compilation, and the "never build the desktop config on the ThinkPad" restriction no longer applies to the kernel. The march gap vs NATIVE is accepted as the point of this change: the desktop loses Zen 5/AVX-512-specific tuning, the ThinkPad stays at baseline. Switching back to NATIVE remains a small change (the cachyOverride pattern lives in git history). Rollback still relies on lanzaboote's signed generations.
