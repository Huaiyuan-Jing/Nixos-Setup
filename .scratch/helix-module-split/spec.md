# Helix Module Split: Per-Service Home Modules

Status: ready-for-agent

## Problem Statement

The common home module is a 250-line kitchen sink mixing the package list, roughly 160 lines of helix editor configuration, swayidle lock/display timeouts, mime handlers, the noctalia program settings, and password-store — a shallow module whose interface is everything it contains. The repo's own convention is per-service modules (fish, kitty, niri, gpg each got one); helix and swayidle never did. Editing the editor means touching a shared file, and "where is the editor config" has no file-name answer.

## Solution

Move the helix configuration and the swayidle configuration into their own per-service modules following the existing fish/kitty/niri/gpg pattern. The common home module becomes imports, the package list, and the remaining glue. No option value changes anywhere: the evaluated home configurations of both hosts stay identical.

## User Stories

1. As the repo maintainer, I want the helix editor configuration in its own per-service module, so that editor changes stop touching the shared kitchen sink.
2. As the repo maintainer, I want the swayidle lock/display timeouts in their own module, so that idle behavior has one address.
3. As the repo maintainer, I want the common home module reduced to packages, imports, and remaining glue, so that reading it no longer requires skimming editor config.
4. As the repo maintainer, I want the per-service convention extended to helix and swayidle, so that the repo structure is uniform.
5. As the repo maintainer, I want the home-manager output identical after the move, so that the refactor is behavior-preserving.
6. As the repo maintainer, I want the swayidle lock command's dependency on the noctalia package preserved, so that session locking keeps working.
7. As the repo maintainer, I want the swayidle display command's dependency on niri preserved, so that monitor power toggling keeps working.
8. As the repo maintainer, I want mime handlers, noctalia settings, and password-store to stay in the common home module for now, so that this spec stays a pure split rather than a redesign.
9. As the repo maintainer, I want helix to remain the default editor, so that nothing about daily editing changes.
10. As the repo maintainer, I want `nix flake check --no-build` green for both hosts, so that the reorganization is verified at the evaluation seam.
11. As an agent navigating the repo, I want "where is the editor config" answered by the directory name, so that navigation stops requiring a full-file read.

## Implementation Decisions

- The helix configuration moves into its own per-service module following the existing pattern of the fish, kitty, niri, and gpg modules; its content — theme, keymaps, the language list, language-server settings, formatters, and the grammar source — is moved verbatim.
- The swayidle configuration moves into its own module; the lock and display commands keep their current derivations from the noctalia and niri packages.
- The common home module keeps its imports (now including the two new modules), the package list, the mime handlers, the noctalia program settings, the password-store settings, and home-manager enablement.
- No option values change anywhere; the evaluated home configurations must be identical.
- No new seams are introduced: the home-manager module seam and the flake-check seam are unchanged.

## Testing Decisions

- A good test asserts the evaluated home-manager configuration of each host is unchanged — the external behavior is the rendered options, not which file sets them.
- The modules under test are the common home module and the two new per-service modules, observed through both hosts' computed configurations.
- Prior art: the toplevel derivation check, which forces full evaluation of both hosts, and the niri check's per-host assert pattern.
- The verification command is `nix flake check --no-build`.

## Out of Scope

- Reorganizing mime handlers, noctalia settings, or password-store out of the common home module.
- Changing any option value, keymap, formatter, or timeout.
- The other architecture-review candidates (the pairing module, the threat-model intent module, host assembly, the mesh-topology module, the niri repo-path option).

## Further Notes

- This spec implements candidate 4 of the 2026-08-22 architecture review.
- A follow-up could apply the same split to the remaining inline concerns if the common home module grows again.
