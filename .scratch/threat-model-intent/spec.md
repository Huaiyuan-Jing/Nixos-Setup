# Threat-Model Intent: One Exposure Table

Status: ready-for-agent

## Problem Statement

The network-exposure intent — the firewall allowlist, the sysctl hardening baseline, and the per-host tailnet bindings — has no single declared home. It is implicit across the shared system module and the host files, and the firewall/sysctl check hand-re-types all fifteen sysctl values and the allowlist as expected values: twin lists that must be edited in lockstep. The avahi 5353 incident showed that upstream modules can silently open ports; today's check catches that, but by re-deriving expectations by hand, which is exactly the drift-prone duplication the review flagged. To understand what is exposed on which host, one must read three files and mentally diff them.

## Solution

One security-intent module declares, per host, the exposure table: the sysctl baseline, the globally allowed TCP/UDP ports, and the per-host tailnet-interface TCP ports. The firewall and sysctl configuration consume the table. The check is reworked from hand-typed expectations to a comparison of each host's computed configuration against the declared table — while keeping the deliberate pin on the current allowlist, so any port auto-opened by an upstream module still trips evaluation. The threat-model scope stays exactly as decided: this concentrates intent, it does not add hardening.

## User Stories

1. As the repo maintainer, I want the network-exposure intent declared in one module, so that the threat-model surface has one address instead of three files.
2. As the repo maintainer, I want the sysctl baseline defined once, so that I stop editing twin copies in the configuration and the check.
3. As the repo maintainer, I want the per-host tailnet binding list declared per host (SSH on both, Ollama on the desktop), so that each host's exposure is a table lookup instead of a scattered option.
4. As the repo maintainer, I want the firewall configuration to consume the intent table, so that the allowlist can never silently diverge from what is declared.
5. As the repo maintainer, I want the sysctl configuration to consume the baseline from the table, so that kernel hardening matches the declaration exactly.
6. As the repo maintainer, I want the check to compare each host's computed configuration against the intent table, so that drift in either direction trips evaluation.
7. As the repo maintainer, I want the check to keep failing when an upstream module auto-opens a port not in the table, so that the avahi-5353 class of surprise still gets caught.
8. As the repo maintainer, I want the avahi 5353 allowance to remain an explicit pinned entry in the table, so that the deliberate exception stays visible rather than accidental.
9. As the repo maintainer, I want the tailscale UDP port and the Syncthing transfer ports to stay in the table unchanged, so that sync and tailnet behavior are untouched by this refactor.
10. As the repo maintainer, I want Steam's closed ports to remain asserted, so that game listeners stay out of the allowlist.
11. As the repo maintainer, I want the strict kernel-level reverse-path filtering on physical interfaces and the loose nftables checkReversePath preserved, so that tailscale keeps working while the physical-interface policy stays strict.
12. As the repo maintainer, I want `nix flake check --no-build` green for both hosts, so that the refactor is verified at the same evaluation seam as before.
13. As an agent navigating the repo, I want "what is exposed, on which host" answerable from one module, so that security questions stop requiring a three-file hunt.
14. As the repo maintainer, I want the check conventions unchanged in shape, so that the reworked check still fits the existing per-host assert pattern.
15. As the repo maintainer, I want AGENTS.md updated to point at the intent module as the place where network exposure is declared, so that future edits happen where the check expects them.

## Implementation Decisions

- A new security-intent module declares the exposure table: the sysctl baseline, the globally allowed TCP and UDP ports, and the per-host tailnet-interface TCP ports, as one per-host declaration.
- The firewall configuration is re-expressed to consume the table; its interface-mapping behavior stays as-is.
- The sysctl configuration consumes the baseline list from the table.
- The declared table pins the current posture exactly: the existing sysctl values, the Syncthing transfer ports, the tailscale port, the explicit avahi exception, and the per-host tailnet bindings.
- The firewall/sysctl check is reworked to compare each host's computed configuration against the declared table; the deliberate allowlist pin remains the residual independent expectation that catches upstream auto-opened ports.
- The threat-model scope ADR is respected: no new hardening, no removal of existing exceptions, and no changes to deferred items (trusted-users, kernel lockdown).
- Machine-specific exposure (the desktop's Ollama tailnet port) is a per-host table entry; the shared part of the table holds the common posture.
- No secrets are involved.

## Testing Decisions

- A good test asserts the evaluated configuration of each host — the external behavior is the computed firewall and sysctl settings — against the declared table, never against module internals or the files that set options.
- The module under test is the security-intent module, observed through both hosts' computed configurations at the flake-check seam.
- Prior art: the existing firewall/sysctl check with its per-host assert pattern, and the shared check helpers used across the check files.
- The verification command is `nix flake check --no-build`, the same evaluation seam the other checks already use for both hosts.

## Out of Scope

- The other architecture-review candidates (the pairing module, host assembly, the helix split, the mesh-topology module, the niri repo-path option).
- Any new hardening, any removal of existing exceptions (avahi stays pinned), and any change to the threat-model scope ADR.
- Kernel policy, boot chain, secret management, and Syncthing behavior.

## Further Notes

- This spec implements candidate 2 of the 2026-08-22 architecture review.
- The check's residual independence is deliberate: the pin itself — that nothing beyond the table appears in the computed config — is what catches upstream drift, and it must not be weakened.
- If the user wants a glossary term for the declared table (e.g. "exposure table"), it can be added to CONTEXT.md; not required for implementation.
