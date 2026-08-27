---
status: accepted
---

# Userspace optimization policy: -march=native -O3 for a curated package set

Extending the kernel optimization policy (ADR-0001) to userspace: a small overlay rebuilds a curated set of CPU-bound packages with `-O3 -march=native`, so each machine compiles its own tuned copies — machine-specific and uncached, matching the self-built-kernel pattern.

The scope is compression libraries (`zstd`, `xz`, `lz4`, `brotli`) and media encoders (`ffmpeg`, `x264`, `x265`, `svt-av1`). We deliberately exclude `openssl` and `zlib` despite their ubiquity: both already carry hand-written assembly with runtime CPUID dispatch, so `-march`/`-O3` buys little, while rebuilding either cascades through almost the whole dependency graph (openssl -> curl/git/ssh, zlib -> nearly everything). The chosen compression libraries are pure-C inner loops where compiler auto-vectorization actually bites, and the encoders are the classic v3/v4 rebuild targets. Note zram and btrfs compression are unaffected — those run in-kernel and were already covered by ADR-0001.

Flags are `-O3 -march=native` only — no LTO, no PGO. That is enough for compression without LTO's build-time cost and breakage risk.

Considered options: the Chaotic-Nyx `pkgsAMD64Microarchs` full-rebuild set (rebuilds the entire closure, no cache); a global `hostPlatform.gcc.arch` override (rebuilds even the toolchain); `-march=x86-64-v3` instead of native (shareable across both hosts, but we already accept machine-specific builds for the kernel and want the last few percent). A per-package overlay was the only way to keep the blast radius bounded.

Consequences: these packages and their reverse dependencies have no binary cache, so every `nixos-unstable` update recompiles them locally. The rollout is staged — `zstd` first as a probe to measure the rebuild cascade and the actual speedup before widening the list. Rollback is simply dropping the overlay. The `-march=native` literal evaluates identically on both hosts but compiles to machine-specific store paths, so neither host's build can serve the other (consistent with the kernel).
