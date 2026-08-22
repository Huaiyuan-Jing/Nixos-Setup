# 02: Nix consumers

**What to build:** The Nix-side consumers switch to the declared facts: Ollama's bind host, both hosts' Open-WebUI base URLs, and the tailnet firewall entry for Ollama all read the topology declaration instead of hard-coded values. Computed bindings on both hosts are identical to today; the existing Ollama/Open-WebUI check still passes.

**Blocked by:** 01 (topology declaration)

**Status:** ready-for-agent

- [ ] Ollama bind host reads the declared IP
- [ ] Both hosts' Open-WebUI base URLs read the declared IP
- [ ] Tailnet firewall entry for Ollama reads the declared facts
- [ ] Computed bindings unchanged on both hosts; existing Ollama/Open-WebUI check green
- [ ] `nix flake check --no-build` passes for both hosts

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
