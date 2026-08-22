# 03: Check rework

**What to build:** The Ollama/Open-WebUI check is reworked to compare each host's computed bindings against the declared topology instead of hand-typed expectations. The tailnet-only and loopback-only assertions stay strict: Ollama bound to the desktop's declared IP, both Open-WebUI instances on loopback, ThinkPad pointing at the desktop. `nix flake check --no-build` passes for both hosts.

**Blocked by:** 02 (Nix consumers)

**Status:** ready-for-agent

- [ ] Check reads expectations from the topology declaration, not hand-typed values
- [ ] Strict bind assertions kept (Ollama tailnet-only, Open-WebUI loopback-only, ThinkPad → desktop)
- [ ] `nix flake check --no-build` passes for both hosts

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
