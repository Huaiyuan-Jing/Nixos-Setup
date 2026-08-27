# 04: Widen the package set

**What to build:** Widen `optimization.nativePackages` to the full curated set — `zstd`, `xz`, `lz4`, `brotli`, `ffmpeg`, `x264`, `x265`, `svt-av1` — and update the check's pinned allowlist to match, keeping `openssl` and `zlib` deliberately excluded.

**Blocked by:** 03 - zstd probe.

**Status:** wontfix

- [ ] The declared list is the full curated set, with `openssl` and `zlib` still absent
- [ ] The check's pinned allowlist matches the widened list and still passes
- [ ] Both hosts' NixOS configurations evaluate green

## Comments

Not actioned: the zstd probe (03) returned NO-GO (~0% gain), so widening was cancelled. See ADR-0005 (status: rejected).
