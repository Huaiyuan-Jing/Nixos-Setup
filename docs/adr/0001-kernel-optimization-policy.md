---
status: superseded by ADR-0017
---

# Kernel optimization policy: self-built NATIVE cachyos-lto kernels on all devices

Superseded on 2026-10-18 by [ADR 0017](0017-cached-cachyos-kernel.md)'s cached-kernel policy, with host-specific selection subsequently recorded in [ADR 0018](0018-desktop-cached-znver4-kernel.md). The body below records the historical decision.

Both machines run the same cachyos-lto kernel, rebuilt locally through chaotic-nyx's `cachyOverride` with `_processor_opt = "NATIVE"` (`-march=native`), so each machine gets the maximum ISA tuning its own CPU supports (Zen 5 + AVX-512 on the desktop, Alder Lake on the ThinkPad). We made this change because nyx caches no cachyos variant above znver4 — and the plain cached variant turns out to be compiled at the x86-64 baseline, since nyx's prepare step applies no march edit when the processor-opt is empty. We accepted losing the kernel binary cache: every kernel version bump means a local recompile on each machine (desktop ~30 min, ThinkPad ~1–3 h), because per-CPU tuning was the point.

Considered options: prebuilt `cachyos-lto-znver4` on the desktop + `cachyos-lto` on the ThinkPad (cached, but march-limited); xanmod kernels from nixpkgs (also baseline march — no gain); a fully custom kernel (more control, more config risk, same build cost). The NATIVE override keeps ThinLTO, `-O3`, BORE + sched_ext, and CPU mitigations, and needs no flake input changes.

Consequences: kernels are uncached and machine-specific, so each host must build only its own config (building the desktop's config on the ThinkPad would produce a kernel tuned for the wrong CPU). `DEBUG_INFO_BTF` must stay enabled for scx/BPF. The build-vars JSON is read from the pinned chaotic input at evaluation time, so a nyx update that moves it breaks the flake loudly — acceptable since updates are manual. Rollback relies on lanzaboote's signed generations.
