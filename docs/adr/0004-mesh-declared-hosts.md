---
status: accepted
---

# Mesh-declared hosts: identity facts live in the mesh declaration

Registering a machine as a host must be cheap and safe: host identity facts (tailnet IP, Syncthing device id) are declared once in the mesh declaration (`modules/mesh/mesh.json`), the flake derives every `nixosConfigurations` entry from it, the Syncthing pairing module derives each host's peer list from it, and the checks iterate whatever hosts the flake has instead of hardcoding names. Adding a machine is therefore: generate its host directory, add one mesh entry, push — no host-name plumbing in the flake, checks, or pairing module.

The alternative — extending the two hardcoded hosts (explicit `mkHost` blocks, a single-peer pairing option, checks named by host, wizard stages listing hosts) — made every new machine a copy-and-patch of N wiring points. The chosen shape keeps per-host *capabilities* in `hosts/<name>/default.nix` while identity facts stay single-source, so onboarding is a script (`scripts/onboard-*.sh`) that only writes the host directory and the mesh entry.

Considered options: (1) hardcode hosts everywhere and have the onboarding script patch each site — every new host needs surgery in ~7 files, each a place to drift; (2) checks keep per-host expectation tables — scales badly past two hosts, and a centrally pinned table duplicates what the host configs already declare. Chosen: checks derive expectations from configs; only the physical-interface allowlist and global invariants stay centrally pinned. Per-host tailnet-port expectations are self-declared in each host's exposure table — accepted trade-off, git-reviewed, consistent with ADR 0003's scope.

Consequences: `topology.json` is renamed `mesh.json` ("topology" is an avoid-term); `desktopTailnetIP` becomes `hosts.desktop.tailnetIP`; security-wizard stage 6 iterates the mesh so rotations rebuild every host; a new host joins the Syncthing mesh on the next switch of the existing hosts. Syncthing peers that share the folder set but are not hosts (e.g. the TrueNAS) are declared under `externalDevices`, not `hosts`, so they are added to every host's device list without spawning a `nixosConfigurations` entry.
