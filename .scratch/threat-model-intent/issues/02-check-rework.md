# 02: Check rework

**What to build:** The firewall/sysctl check is reworked from hand-typed expectations to a comparison of each host's computed configuration against the declared exposure table. The deliberate allowlist pin remains the residual independent expectation: any port auto-opened by an upstream module that is not in the table still trips evaluation. `nix flake check --no-build` passes for both hosts.

**Blocked by:** 01 (intent module + consuming config)

**Status:** ready-for-agent

- [ ] Check compares each host's computed firewall config against the declared table
- [ ] Check compares each host's computed sysctl config against the declared baseline
- [ ] Allowlist pin kept: ports outside the table still fail the check
- [ ] Per-host tailnet bindings still asserted per host
- [ ] `nix flake check --no-build` passes for both hosts

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
