# Mesh Topology: One Home for Pairing Facts

Status: ready-for-agent

## Problem Statement

The desktop's tailnet IP is a raw constant in six places across four files: the Ollama bind on the desktop, the Open-WebUI base URLs on both hosts, the check expectations, and the wizard's runtime probes. The service port numbers (SSH, Ollama, Open-WebUI, Syncthing GUI) scatter the same way. A tailnet renumbering means six coordinated edits with no single place that declares the pairing facts — the check and the configuration can drift from each other, and the wizard can drift from both.

## Solution

A mesh-topology module declares the pairing facts — the desktop's tailnet IP and the service port numbers — as one attrset readable by both the Nix evaluation and the wizard script. Ollama's bind, both hosts' Open-WebUI base URLs, the check, and the wizard consume the declaration. Syncthing device ids stay per-host under the published pairing spec; a later merge may move them here. The threat model is untouched: bindings remain tailnet-only and loopback-only exactly as declared.

## User Stories

1. As the repo maintainer, I want the desktop's tailnet IP declared once, so that a renumbering is one edit instead of six.
2. As the repo maintainer, I want Ollama's bind address to consume the declared IP, so that the desktop's binding cannot drift from the declaration.
3. As the repo maintainer, I want both hosts' Open-WebUI base URLs to consume the declared IP, so that the ThinkPad keeps pointing at the right address automatically.
4. As the repo maintainer, I want the check expectations to read the declared facts, so that the check stops re-typing the IP by hand.
5. As the repo maintainer, I want the wizard probes to reference the declared facts, so that runtime verification matches the declaration without hard-coded numbers.
6. As the repo maintainer, I want the service port numbers declared alongside the IP, so that port facts stop scattering across modules and scripts.
7. As the repo maintainer, I want the declaration shaped so both the Nix evaluation and the wizard can read it, so that one source feeds both consumers.
8. As the repo maintainer, I want the check to keep asserting that computed bindings match the declared topology, so that drift between declaration and config trips evaluation.
9. As the repo maintainer, I want Syncthing device ids to stay per-host for now, so that this spec does not reopen the published pairing spec.
10. As the repo maintainer, I want the future merge of the pairing module's peer ids into the topology module recorded, so that the roadmap is visible to the next review.
11. As the repo maintainer, I want `nix flake check --no-build` green for both hosts, so that the change is verified at the evaluation seam.
12. As the repo maintainer, I want the tailnet-only and loopback-only bindings preserved exactly, so that the threat model is untouched by this work.

## Implementation Decisions

- A mesh-topology module declares the pairing facts: the desktop's tailnet IP and the service port numbers currently in use.
- The declaration is shaped so both the Nix evaluation and the wizard script can read the same facts — a plain data file (key-value or JSON) that the script parses and the Nix modules import.
- Ollama's host, both hosts' Open-WebUI base URLs, and the tailnet firewall entry for Ollama consume the declared facts.
- The Ollama/Open-WebUI check is reworked to compare computed values against the declared facts instead of hand-typed expectations.
- The wizard's probe commands reference the same declaration.
- Syncthing device ids remain per-host declarations, owned by the published pairing spec; a later merge may move them into this module.
- The threat-model scope is unchanged: all bindings stay tailnet-only and loopback-only exactly as declared.

## Testing Decisions

- A good test asserts each host's computed bindings against the declared topology at the flake-check seam — the external behavior is what each service binds to on each host.
- The module under test is the mesh-topology module and its consumers, observed through both hosts' computed configurations.
- Prior art: the Ollama/Open-WebUI check and the firewall/sysctl check's per-host assert conventions.
- The verification command is `nix flake check --no-build`, with the wizard's probes remaining the human-performed runtime verification.

## Out of Scope

- Moving Syncthing device ids into the topology module (recorded as a future merge only).
- The other architecture-review candidates (the pairing module, the threat-model intent module, host assembly, the helix split, the niri repo-path option).
- Any change to which services are exposed or where they bind.

## Further Notes

- This spec implements candidate 5 of the 2026-08-22 architecture review.
- The wizard script has a generated library section that must not be hand-edited; only its stage sections may reference the declared facts.
- If the user wants a glossary term for the declared facts (e.g. "pairing topology"), it can be added to CONTEXT.md; not required for implementation.
