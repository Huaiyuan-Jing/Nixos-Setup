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
# Why the pathExists gate: the wrapper derivation's src IS the bundle
# directory, so Nix copies it into the store the moment the derivation is
# instantiated. Referencing a not-yet-present directory would break evaluation
# of every host's toplevel drvPath (checks/09-toplevel-drv.nix). While the
# bundle is missing we therefore leave the Electron wrapper out of
# home.packages and emit a warning; the codex CLI (nixpkgs, drives the app at
# runtime) is installed unconditionally.
#
# Two consequences of the gate to keep in mind:
#   - with the bundle present, `nix flake check` (checks/09 forces toplevel
#     drvPath) copies the whole bundle dir into the store at eval time — keep
#     the dir free of junk (Syncthing temp files would be copied too);
#   - the gate only checks presence, not completeness: a half-synced bundle
#     passes eval and then fails the wrapper's BUILD (its installPhase tests
#     electron/app.asar/...), so wait for the sync to finish before switching.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  cfg = config.programs."codex-desktop";
  bundlePresent = builtins.pathExists cfg.bundlePath;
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
      ++ lib.optionals bundlePresent [
        (pkgs.callPackage "${inputs.codex-desktop-nixos}/package.nix" {
          codexAppSrc = cfg.bundlePath;
        })
      ];
    warnings = lib.optionals (!bundlePresent) [
      "Codex Desktop bundle not found at ${toString cfg.bundlePath}; the Electron wrapper is not installed yet (the codex CLI is). Drop the unpacked official Codex Desktop app there (electron, resources/app.asar, content/webview, resources/plugins/openai-bundled) and rebuild — see AGENTS.md."
    ];
  };
}
