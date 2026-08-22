# 03: Firewall allowlist + sysctl baseline

**What to build:** The tailnet trusted-interface bypass is removed and replaced with an explicit allowlist: the tailscale UDP port and the Syncthing transfer ports globally, and sshd plus Ollama only on the tailnet interface. Steam's port openings are removed from both hosts. A hardening sysctl baseline is added. Flake checks assert all of the above for both hosts.

**Blocked by:** 01 (sops-nix scaffolding + flake checks seam)

**Status:** ready-for-agent

- [x] trustedInterfaces removed from the firewall configuration
- [x] Allowlist matches spec: tailscale UDP port + Syncthing ports globally, 22 and 11434 on the tailnet interface only, GUI port dropped
- [x] Steam Remote Play, dedicated server, and LAN-transfer port openings removed
- [x] Hardening sysctls set (kptr_restrict, dmesg_restrict, SYN cookies, redirect hardening, strict reverse-path filtering on physical interfaces, unprivileged BPF disabled)
- [x] Check file asserts firewall + sysctl options for both hosts; `nix flake check --no-build` passes

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
