---
status: accepted
---

# Remove the Horizon launcher from both hosts

On 2026-11-25 the user asked to remove the Horizon launcher from both hosts. `modules/horizon/horizon.nix` and its import in `modules/home/common.nix` are gone, the `horizon` flake input is removed from `flake.nix`, and `nix flake lock` pruned it (and its `nixpkgs` node) from `flake.lock`. Both hosts share the common home configuration, so the removal applies to the Framework laptop and the desktop on their next switch.

Decision:
- Delete `modules/horizon/` and its import in `modules/home/common.nix`.
- Remove the `horizon` input from `flake.nix` and the stale lock entries.
- Drop the Horizon section and the external-dependency entry from `AGENTS.md`.

Considered options: keeping the package installed but removing the desktop entry (rejected — the user asked for removal of Horizon, not just hiding its launcher); keeping the flake input for icons/docs while dropping the module (rejected — an unreferenced input is dead weight and still gets fetched).

Consequences: the `horizon-launcher` command and desktop entry disappear once each host switches. A `~/.local/share/applications/horizon-launcher.desktop` written at runtime by the launcher and any downloaded game files are runtime state; remove them by hand if they are no longer wanted. No Mojang files were ever managed by Nix, so nothing else on disk changes.
