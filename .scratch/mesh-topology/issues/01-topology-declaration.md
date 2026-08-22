# 01: Topology declaration

**What to build:** A mesh-topology declaration file records the pairing facts — the desktop's tailnet IP and the service port numbers (SSH, Ollama, Open-WebUI, Syncthing GUI) — in a shape both the Nix evaluation and the wizard script can read (a plain data file the script parses). Nothing consumes it yet; this ticket just establishes the single source.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Data file declares the desktop tailnet IP and the four service port numbers
- [ ] Shape is readable by both Nix evaluation and the wizard script (key-value or JSON)
- [ ] No config behavior changed by this ticket alone; checks still green

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
