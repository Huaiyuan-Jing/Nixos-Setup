# modules/codex-desktop/codex-desktop.nix
# Codex Desktop (OpenAI) on both hosts, from the pinned mwmdev/codex-desktop-nixos
# flake input (checks/18-codex-desktop.nix pins the wiring).
#
# That upstream repo only wraps a *user-provided*, already-unpacked official
# Codex Desktop Electron bundle — it cannot fetch or redistribute OpenAI's
# proprietary app. The bundle is therefore runtime state (like
# ~/.ssh/authorized_keys), not repo content: drop the unpacked app at the
# bundlePath and rebuild. ~/Code is Syncthing-synced between both x86_64 hosts,
# so one unpacked bundle serves both machines.
#
# Why the completeness gate: the wrapper derivation's src IS the bundle
# directory, so Nix copies it into the store the moment the derivation is
# instantiated — referencing a not-yet-present directory would break every
# host's toplevel drvPath eval (checks/09-toplevel-drv.nix). The shared
# predicate (./bundle.nix) gates on artifact completeness (electron,
# resources/app.asar, content/webview/index.html, bundled openai-bundled
# marketplace) so a half-synced bundle is treated as absent: never attached,
# never a broken eval, never an intermittent build failure. While the bundle is
# missing or incomplete we leave the Electron wrapper out of home.packages and
# emit a warning listing the missing files; the codex CLI (nixpkgs, drives the
# app at runtime) is installed unconditionally.
#
# Consequences of the gate to keep in mind:
#   - with a complete bundle present, `nix flake check` (checks/09 forces
#     toplevel drvPath) copies the whole bundle dir into the store at eval time
#     — keep the dir free of junk (Syncthing temp files would be copied too);
#   - a bundle that passes the gate but is internally corrupt still fails the
#     wrapper's BUILD loudly (upstream package.nix installPhase) — deliberate.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  cfg = config.programs."codex-desktop";
  bundleCheck = import ./bundle.nix {inherit lib;};
  missing = bundleCheck.missingArtifacts cfg.bundlePath;
  bundleUsable = missing == [];
in {
  options.programs."codex-desktop" = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to install Codex Desktop (Electron wrapper) and the codex CLI.";
    };
    bundlePath = lib.mkOption {
      type = lib.types.path;
      default = /home/hyjing/Code/codex-app;
      description = "Directory of the unpacked official Codex Desktop Electron bundle.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages =
      [pkgs.codex]
      ++ lib.optionals bundleUsable [
        (pkgs.callPackage "${inputs.codex-desktop-nixos}/package.nix" {
          codexAppSrc = cfg.bundlePath;
        })
      ];
    warnings = lib.optionals (!bundleUsable) [
      "Codex Desktop bundle at ${toString cfg.bundlePath} is missing required file(s): ${lib.concatStringsSep ", " missing}. The Electron wrapper is not installed yet (the codex CLI is). Wait for the Syncthing sync / finish extracting the official app (needs electron, resources/app.asar, content/webview/index.html and the bundled openai-bundled plugin marketplace), then rebuild."
    ];
  };
}
