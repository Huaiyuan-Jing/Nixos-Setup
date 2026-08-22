# Syncthing Pairing: One Deep Module

Status: ready-for-agent

## Problem Statement

The Syncthing pairing between the ThinkPad and the desktop is declared twice. Each host file carries the same four folders, the same folder ids and paths, the same GUI loopback binding, and the same user/group/dataDir plumbing — with only the peer device differing. The twin declarations must be edited in lockstep: adding a shared folder, rotating a device id, or changing the GUI hardening means touching both files, and any drift between them silently breaks cross-host sync (folder ids stop matching, a folder appears on one host only). Verification today proves only that the GUI is loopback-bound; nothing proves the two hosts declare the same folder set. The architecture review (2026-08-22) ranked this the top deepening: the largest duplicated implementation in the repo and the sharpest new test surface.

## Solution

One deep module: a shared Syncthing pairing module whose interface is the peer device (name + id). The implementation owns the folder set, folder ids, paths, GUI loopback binding, and port behavior. Both hosts import the module and set only their peer, so the machine-specific part is visibly the only variant. A flake check then asserts that the two hosts' computed Syncthing settings are identical and match the declared pairing, so any divergence between hosts trips `nix flake check --no-build`.

## User Stories

1. As the repo maintainer, I want the four shared folders (Documents, Code, Config, CalibreLib) declared once, so that I edit a single place when the folder set changes.
2. As the repo maintainer, I want the folder ids and paths owned by one module, so that ids can never drift between the hosts and desync the pairing.
3. As the repo maintainer, I want the GUI loopback binding (127.0.0.1:8384) owned by the pairing module, so that the hardening survives any future host edit.
4. As the repo maintainer, I want the Syncthing user, group, and dataDir owned by the pairing module, so that this identical plumbing stops being duplicated.
5. As the repo maintainer, I want each host file to declare only its peer device (name + id), so that the machine-specific part is visibly the only variant across the two hosts.
6. As the repo maintainer, I want a flake check that both hosts' computed folder maps are identical, so that drift between hosts trips `nix flake check --no-build`.
7. As the repo maintainer, I want a flake check that each host has exactly one peer device with the declared id, so that a stray or renamed device entry trips evaluation.
8. As the repo maintainer, I want the existing GUI-loopback check absorbed into the pairing check, so that the two checks stop covering overlapping ground.
9. As the repo maintainer, I want adding a third machine to the pairing to be a single peer-option block, so that a new host cannot forget a folder.
10. As the repo maintainer, I want the Syncthing firewall ports and transfer behavior unchanged, so that this refactor is invisible to the network posture and the threat model.
11. As the repo maintainer, I want the GUI password to stay in pass, not in the repository, so that no secret leaks into this refactor and the public history stays clean.
12. As the repo maintainer, I want the per-machine runtime Syncthing config directory untouched, so that GUI credentials and per-host runtime settings continue to live outside git.
13. As the repo maintainer, I want `ignorePerms` and `openDefaultPorts` behavior identical after the refactor, so that sync semantics do not change.
14. As the repo maintainer, I want AGENTS.md updated to describe the pairing module, so that future agents work from accurate facts about where the pairing lives.
15. As the repo maintainer, I want `nix flake check --no-build` green for both hosts after the change, so that the refactor is verified at evaluation before any switch.

## Implementation Decisions

- A new shared pairing module (a NixOS module) is introduced whose option interface is limited to the peer device: a name and an id. The implementation sets the complete Syncthing declaration: user, group, dataDir, GUI address bound to loopback, the four folders with their ids, paths, and ignorePerms, and the existing port behavior.
- Both host configurations import the pairing module and set only their peer (the ThinkPad sets the Desktop peer with its current id; the desktop sets the Laptop peer with its current id). The existing ids are moved, not changed.
- The folder set is unchanged: Documents, Code, Config, and CalibreLib with their current ids and paths under the home directory, each with ignorePerms enabled.
- The pairing module does not touch the firewall; Syncthing's transfer ports and the tailscale port stay exactly as they are today.
- No secrets enter the repository: the GUI password remains in pass, and nothing else in the module is secret material, consistent with the repo-recreation ADR.
- Verification stays at the existing flake-check seam. A new check asserts that both hosts' computed Syncthing settings are identical (same folder map, same GUI address, same port behavior) and that each host has exactly one peer device with the declared id; this absorbs the assertion currently in the Syncthing GUI check.
- Machine-specific knowledge stays in host files: peer ids remain per-host declarations in this work. A shared topology module for pairing facts (tailnet IP, ports, device ids) was a separate review candidate and is deliberately not introduced here.
- Documentation is updated to reflect the new module and to remove any now-stale claims about where the Syncthing declaration lives.

## Testing Decisions

- A good test asserts the evaluated configuration of each host — the external behavior is "what services.syncthing computes on this host" — never the internals of the pairing module or which file sets an option.
- The module under test is the pairing module, observed through both hosts' computed Syncthing settings at the flake-check seam.
- Prior art: the Syncthing GUI check (per-host assert pattern), the sshd check (per-host assert helper), and the shared check helpers already used across the check files.
- The verification command is `nix flake check --no-build`, the same evaluation seam the rest of the checks already use for both hosts.

## Out of Scope

- The other architecture-review candidates: the threat-model intent module, host assembly via mkHost, splitting helix out of the home kitchen sink, the mesh-topology pairing-facts module, and the niri repo-path option.
- Any change to the firewall allowlist or the sysctl baseline.
- Syncthing runtime configuration: GUI credentials, the per-machine config directory, versioning, encryption, or folder topology changes.
- Any secret-management changes (pass stays the only secret store).
- Adding a third machine's host configuration (the interface makes it cheap, but it is not part of this work).

## Further Notes

- This spec implements candidate 1 of the 2026-08-22 architecture review. The mesh-topology candidate may later absorb the peer-id interface this module introduces, moving the ids out of host files entirely.
- The domain glossary has no term for this pairing today; if the user wants one (e.g. "Syncthing pairing" naming the module's responsibility), it can be added to CONTEXT.md — not required for implementation.
- The pairing module must keep the Syncthing GUI loopback-bound and the tailnet-only assumptions intact; any regression there would violate the threat model ADR.
