# 04: Wizard probes

**What to build:** The wizard's runtime probe commands (socket and ruleset checks for the SSH, Ollama, Open-WebUI, Syncthing GUI ports and the desktop tailnet IP) reference the topology declaration instead of hard-coded numbers. The wizard's generated library section is not hand-edited; only the stage sections change.

**Blocked by:** 01 (topology declaration)

**Status:** ready-for-agent

- [ ] Probe commands reference the declared facts
- [ ] Hard-coded IP and port numbers removed from the probe stages
- [ ] Wizard library section untouched
- [ ] Script still runs (syntax check) and prints the same probe intent

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
