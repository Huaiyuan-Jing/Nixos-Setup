# Spec: CachyOS v3-compiled Proton on both hosts' Steam

Status: done

## Problem Statement

Both hosts run Steam with whatever Proton builds Steam ships itself. The owner wants Steam to use the CachyOS Proton build compiled for the x86-64-v3 microarchitecture — the only genuinely march-optimized prebuilt package chaotic-nyx caches besides the kernels (verified earlier: the `pkgsx86_64_v2/v3/v4` package sets are not cached, and the other chaotic packages are non-optimized git builds).

## Solution

`programs.steam.extraCompatPackages = [ pkgs.proton-cachyos_x86_64_v3 ];` in the shared `modules/system/apps.nix`, so both hosts expose the CachyOS v3 Proton as a Steam Play compatibility tool. The package comes from the chaotic overlay (already wired via `inputs.chaotic.nixosModules.default`) and is a cached tarball build — no local compilation. Both CPUs support x86-64-v3 (Alder Lake and Zen 5).

## User Stories

1. As the owner, I want Steam on both hosts to offer the CachyOS x86-64-v3 Proton build, so that games run with the march-optimized Wine/Proton stack instead of the default builds.
2. As the owner, I want this to be a pure cache hit (no local compilation), so that it stays consistent with the prebuilt-package policy.
3. As the owner, I want a flake check pinning the compat tool, so that a regression (e.g. dropping the package) fails loudly.

## Implementation Decisions

- Shared module change only (`modules/system/apps.nix`); both hosts already enable Steam there.
- `checks/12-steam-proton.nix` asserts each host's `extraCompatPackages` contains the chaotic `proton-cachyos_x86_64_v3` drvPath, and that its source tarball is the `x86_64_v3` build.
- The v3 variant is identified by its `-x86_64_v3.tar.xz` tarball in nyx's `pkgs/proton-bin` override; the drvPath comparison covers it exactly.

## Out of Scope

- Forcing the v3 Proton as default for all titles (that's a Steam-side setting, not NixOS).
- Non-v3 `proton-cachyos`, `proton-ge-custom`, `gamescope_git`, `mangohud_git`.
- Replacing the Steam client itself (chaotic ships no Steam client).
