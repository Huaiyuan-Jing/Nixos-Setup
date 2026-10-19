---
status: rejected
---

# Userspace optimization: -O3 -march=native for a curated package set

Proposal: extend the kernel optimization policy (ADR-0001) to userspace — an overlay rebuilding a curated set of CPU-bound packages (`zstd`, `xz`, `lz4`, `brotli`, `ffmpeg`, `x264`, `x265`, `svt-av1`) with `-O3 -march=native`, staged behind a `zstd` probe.

Rejected. The probe measured `zstd` (the flagship compression library) on the desktop's Zen 5 CPU and found ~0% gain: `-b1` 667.5 vs 657.0 MB/s, `-b3` 356.6 vs 359.2 MB/s (stock marginally faster), decompression ~identical. These packages either dispatch hand-written SIMD at runtime (zstd/xz/lz4, media encoders) or are memory-bandwidth-bound, so compiler `-march`/`-O3` adds nothing. The same argument the proposal used to exclude `openssl`/`zlib` turns out to apply to the compression libraries and media encoders as well.

Consequence: userspace `-march=native` is not pursued. At the time, in-kernel compression (zram, btrfs) was covered by ADR-0001's native tuning. [ADR 0017](0017-cached-cachyos-kernel.md) subsequently replaced that policy with a shared cached generic kernel. If a future user-space package appears with non-assembly, compiler-vectorizable hot loops, this decision can be reopened with a fresh probe.
