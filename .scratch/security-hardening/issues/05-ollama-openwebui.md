# 05: Ollama + Open-WebUI binding

**What to build:** The desktop's Ollama binds to its tailnet IP only with origins restricted to the local Open-WebUI origins. Open-WebUI binds to loopback on both hosts. The ThinkPad's Open-WebUI keeps pointing at the desktop's tailnet IP while the desktop's points at loopback.

**Blocked by:** 03 (firewall allowlist + sysctl baseline)

**Status:** ready-for-agent

- [x] Desktop Ollama host set to its tailnet IP; wildcard OLLAMA_ORIGINS replaced with the local Open-WebUI origins
- [x] Open-WebUI binds to 127.0.0.1 on both hosts
- [x] Per-host OLLAMA_BASE_URL: desktop loopback, ThinkPad desktop tailnet IP
- [x] Check file asserts Ollama + Open-WebUI options for both hosts; `nix flake check --no-build` passes

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
