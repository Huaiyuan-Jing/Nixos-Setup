# 02: Optimization check

**What to build:** An auto-registered flake check that (a) asserts the declared `optimization.nativePackages` equals the pinned allowlist, and (b) asserts each listed package's evaluated derivation carries `-O3` and `-march=native`, so any silent drift in the list or the flags trips `nix flake check --no-build`.

**Blocked by:** 01 - Native-packages option.

**Status:** ready-for-agent

- [ ] The check reads the package list from the module option, not a hardcoded copy
- [ ] The check fails when a package is added to or removed from the list without updating the pinned allowlist
- [ ] The check fails when a listed package's derivation loses `-O3` or `-march=native`
- [ ] `nix flake check --no-build` passes for both hosts
