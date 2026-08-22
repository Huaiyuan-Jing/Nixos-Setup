# 04: Tailnet-only sshd

**What to build:** sshd is enabled on both hosts with pubkey-only authentication and root login disabled. Its port is already restricted to the tailnet interface by the firewall allowlist, so the service is a tailnet-only service.

**Blocked by:** 03 (firewall allowlist + sysctl baseline)

**Status:** ready-for-agent

- [x] openssh enabled on both hosts via a shared module
- [x] Password and keyboard-interactive authentication disabled; root login disabled
- [x] Check file asserts the sshd settings for both hosts; `nix flake check --no-build` passes

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
