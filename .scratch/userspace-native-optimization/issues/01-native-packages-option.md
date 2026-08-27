# 01: Native-packages option

**What to build:** Replace the overlay's hardcoded `optimized = ["zstd"]` list with a module option `optimization.nativePackages` (a list of package names, defaulting to `["zstd"]`), mirroring the `securityExposure` pattern, so the overlay and the flake check share one source of truth. The overlay consumes the option and rebuilds each listed package with `-O3 -march=native`.

**Blocked by:** None (can start immediately).

**Status:** resolved

- [x] The optimized-package list is declared in a module option, not a hardcoded binding
- [x] The overlay rebuilds each listed package with `-O3 -march=native`
- [x] Evaluating `pkgs.zstd` shows the derivation carries `-O3` and `-march=native`
- [x] Both hosts' NixOS configurations still evaluate

## Comments

Implemented and reverted: the probe (03) showed ~0% gain for zstd, so the feature was rejected (ADR-0005 status: rejected) and the code removed.
