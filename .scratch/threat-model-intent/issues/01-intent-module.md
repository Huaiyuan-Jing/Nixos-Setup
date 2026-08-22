# 01: Intent module + consuming config

**What to build:** A security-intent module declares the exposure table: the sysctl baseline, the globally allowed TCP/UDP ports, and the per-host tailnet-interface TCP ports (SSH on both, Ollama on the desktop). The firewall and sysctl configuration are re-expressed to consume the table, pinning the current posture exactly — including the avahi 5353 exception and the Syncthing/tailscale ports. The computed firewall and sysctl settings on both hosts are identical to today, so the existing firewall/sysctl check still passes.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Exposure table declared once, per host, covering sysctl baseline, allowed ports, and tailnet bindings
- [ ] Firewall configuration consumes the table
- [ ] Sysctl configuration consumes the baseline from the table
- [ ] Computed settings on both hosts are unchanged: existing firewall/sysctl check still green
- [ ] Threat-model scope untouched: no new hardening, avahi exception still pinned

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
