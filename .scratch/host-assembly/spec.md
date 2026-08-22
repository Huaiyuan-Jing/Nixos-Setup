# Host Assembly: One mkHost Function

Status: ready-for-agent

## Problem Statement

The two host configurations in the flake repeat the same assembly ceremony: the shared module list and the entire home-manager wiring block (global packages, user packages, extra special args, backup file extension) are copied per host, and the identical SecureBoot boot block appears in both host files. Adding a third machine means copying roughly fifteen lines of ceremony, and nothing but a hostname smoke check currently stands between the two copies drifting apart.

## Solution

One host-assembly function in the flake whose interface is the host name, the host's extra modules, and the host's home configuration import. The implementation assembles the system configuration — the chaotic overlay, the boot shim, the shared system module, and the home-manager wiring — once. Hosts become small data blocks that contribute only what is actually machine-specific.

## User Stories

1. As the repo maintainer, I want host assembly defined once as a function, so that each host file shrinks to a data description of what differs.
2. As the repo maintainer, I want the home-manager wiring block declared once, so that it cannot drift between hosts.
3. As the repo maintainer, I want the shared module list (chaotic overlay, boot shim, common system module) part of the assembly, so that a new host cannot forget one of them.
4. As the repo maintainer, I want each host to contribute only its own extra modules and its home file, so that the machine-specific part is visibly minimal.
5. As the repo maintainer, I want the identical SecureBoot boot block folded into the shared assembly, so that the bootloader configuration stops being duplicated.
6. As the repo maintainer, I want adding a third machine to be a new data block rather than a copy of wiring, so that onboarding a host is cheap and safe.
7. As the repo maintainer, I want the existing checks — hostname smoke, toplevel derivation, firewall, sshd, and the rest — to keep passing unchanged, so that the refactor provably preserves behavior.
8. As the repo maintainer, I want per-host home-manager user wiring to remain explicit per host, so that each host's home configuration stays visibly tied to its own file.
9. As the repo maintainer, I want the flake's check auto-registration untouched, so that adding checks stays a file drop.
10. As the repo maintainer, I want `nix flake check --no-build` green for both hosts, so that the refactor is verified at the evaluation seam before any switch.

## Implementation Decisions

- A host-assembly function replaces the duplicated assembly in the flake; its interface is the host name, the host's extra modules, and the host's home configuration import.
- The implementation assembles the system configuration with the chaotic overlay module, the boot shim module, the shared system module, and the home-manager wiring with its current settings (global packages, user packages, extra special args, backup file extension).
- The identical boot block (SecureBoot shim, sbctl bundle path, generation limit, disabled upstream bootloader) becomes part of the shared assembly so it is declared once.
- The per-host home-manager user wiring stays per host, passing the host's own home file into the assembly interface.
- Host-specific option blocks (Ollama, power management, the Syncthing pairing, and so on) remain in the host files; only the assembly ceremony moves.
- The flake's check registration mechanism is unchanged, and no new inputs or dependencies are introduced.

## Testing Decisions

- A good test here is behavioral preservation: the existing checks already evaluate both assembled host configurations, so the refactor must keep every one of them green — the external behavior is "the same options compute on each host."
- The modules under test are the assembled host configurations, observed through the existing checks; the hostname smoke check and the toplevel derivation check together force full evaluation of both hosts.
- Prior art: the smoke check, the toplevel derivation check, and the per-host assert helper.
- The verification command is `nix flake check --no-build`, plus a build dry-run on at least one host before switching.

## Out of Scope

- The other architecture-review candidates (the pairing module, the threat-model intent module, the helix split, the mesh-topology module, the niri repo-path option).
- Hardware configurations, per-host option blocks, and any change to check auto-registration.
- Adding a third machine's host configuration (the interface makes it cheap, but it is not part of this work).

## Further Notes

- This spec implements candidate 3 of the 2026-08-22 architecture review.
- The assembly function is deliberately small: it must stay a description of shared ceremony, not grow into a place where machine-specific behavior hides.
