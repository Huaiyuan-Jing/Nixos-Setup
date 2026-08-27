# 01: Native-packages option

**What to build:** Replace the overlay's hardcoded `optimized = ["zstd"]` list with a module option `optimization.nativePackages` (a list of package names, defaulting to `["zstd"]`), mirroring the `securityExposure` pattern, so the overlay and the flake check share one source of truth. The overlay consumes the option and rebuilds each listed package with `-O3 -march=native`.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] The optimized-package list is declared in a module option, not a hardcoded binding
- [ ] The overlay rebuilds each listed package with `-O3 -march=native`
- [ ] Evaluating `pkgs.zstd` shows the derivation carries `-O3` and `-march=native`
- [ ] Both hosts' NixOS configurations still evaluate
