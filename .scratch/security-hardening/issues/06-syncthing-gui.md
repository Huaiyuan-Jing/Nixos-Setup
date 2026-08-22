# 06: Syncthing GUI lockdown

**What to build:** The Syncthing GUI binds to 127.0.0.1 on both hosts. Its port is already out of the firewall allowlist, so the GUI becomes reachable only via loopback or an SSH port-forward.

**Blocked by:** 03 (firewall allowlist + sysctl baseline)

**Status:** ready-for-agent

- [x] GUI address set to 127.0.0.1:8384 on both hosts
- [x] Check file asserts the GUI address for both hosts; `nix flake check --no-build` passes

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
