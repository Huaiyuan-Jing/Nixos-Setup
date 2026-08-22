# Niri Repo Path: Host-Owned Option

Status: ready-for-agent

## Problem Statement

The shared niri home module hard-codes the checkout location of this repository — a machine fact living at a shared seam. Both hosts happen to use the same path today because the Code folder is Syncthing-synced, but the coupling is implicit: if a checkout moves on one machine, every home configuration breaks silently, and the existing niri check is weak by design (evaluation cannot see untracked files), so nothing catches a broken path before runtime.

## Solution

Give the niri module a repo-path option set per host, defaulting to the current location, and keep the out-of-store symlink design that lets the gitignored, Syncthing-synced layout file reach niri at runtime. Strengthen the check to assert that the resolved source is outside the store and equals the declared path, while recording the known limitation rather than papering over it.

## User Stories

1. As the repo maintainer, I want the niri config source path to be an option set per host, so that a machine fact stops living in a shared module.
2. As the repo maintainer, I want each host file able to declare its own repo path, so that a checkout move on one machine is a one-host edit.
3. As the repo maintainer, I want the out-of-store symlink behavior preserved, so that the gitignored, Syncthing-synced layout file keeps reaching niri at runtime.
4. As the repo maintainer, I want the check to assert that the source is not a store path, so that an accidental store copy — which drops the layout file — trips evaluation.
5. As the repo maintainer, I want the check to assert that the declared path is what the host actually uses, so that host edits and module defaults cannot drift.
6. As the repo maintainer, I want the default path to remain the current repo location, so that both hosts keep working with zero host edits.
7. As the repo maintainer, I want the known limitation — untracked files are invisible at evaluation — recorded explicitly, so that nobody mistakes the eval check for runtime coverage.
8. As the repo maintainer, I want `nix flake check --no-build` green for both hosts, so that the change is verified at the evaluation seam.
9. As the repo maintainer, I want the documented design (runtime symlink to the repo, gitignored layout) kept accurate, so that the design intent stays legible to future agents.

## Implementation Decisions

- The niri module gains an option for the repo path used by the out-of-store symlink; the default is the current repo location, and each host may override it.
- The out-of-store symlink implementation is preserved unchanged; it exists so the gitignored, Syncthing-synced layout file reaches the runtime configuration.
- The check is strengthened from "the config entry exists" to asserting that the resolved source is outside the store and equals the declared path.
- The known evaluation limitation — untracked files are not observable at eval — is recorded in the check and the documentation, not worked around.
- No change to which files niri reads, or to the layout file's gitignored status.

## Testing Decisions

- A good test asserts the evaluated configuration's source attribute is an out-of-store path matching the declared option — the external behavior is what path each host's home config points at.
- The module under test is the niri module, observed through both hosts' computed configurations at the flake-check seam.
- Prior art: the existing niri check and the per-host check helper.
- The verification command is `nix flake check --no-build`; the check is still an eval seam and remains weak against untracked-file problems by design.

## Out of Scope

- Moving the repository checkout or relocating the synced Code folder.
- Changing how the layout file is handled or its gitignored status.
- The other architecture-review candidates (the pairing module, the threat-model intent module, host assembly, the helix split, the mesh-topology module).

## Further Notes

- This spec implements candidate 6 of the 2026-08-22 architecture review.
- The out-of-store symlink decision was made after a real breakage (the flake source farm excluded the untracked layout file); it is load-bearing and must not be replaced by a store copy.
