# 02: Optimization check

**What to build:** An auto-registered flake check that (a) asserts the declared `optimization.nativePackages` equals the pinned allowlist, and (b) asserts each listed package's evaluated derivation carries `-O3` and `-march=native`, so any silent drift in the list or the flags trips `nix flake check --no-build`.

**Blocked by:** 01 - Native-packages option.

**Status:** resolved

- [x] The check reads the package list from the module option, not a hardcoded copy
- [x] The check fails when a package is added to or removed from the list without updating the pinned allowlist
- [x] The check fails when a listed package's derivation loses `-O3` or `-march=native`
- [x] `nix flake check --no-build` passes for both hosts

## Comments

Implemented and reverted: the probe (03) showed ~0% gain for zstd, so the feature was rejected (ADR-0005 status: rejected) and the code removed.
