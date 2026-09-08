# checks/18-codex-desktop.nix
# Pins the codex-desktop wiring (both hosts, one declaration):
#   - the desktop module is imported from the shared home config and consumes
#     the pinned codex-desktop-nixos flake input
#   - the codex CLI (pkgs.codex) is in home.packages whenever the feature is on
#   - the Electron wrapper is attached ONLY while a *complete* unpacked
#     official bundle is present at the shared bundlePath (~/Code/codex-app,
#     runtime state): the module gates on artifact completeness via ./bundle.nix
#     (electron, resources/app.asar, content/webview/index.html, bundled
#     openai-bundled marketplace), so a half-synced bundle is treated as absent
#     and never reaches a derivation src (checks/09-toplevel-drv forces drvPath
#     eval) — the gate must never be "simplified" away.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  bundleCheck = import ../modules/codex-desktop/bundle.nix {inherit lib;};

  moduleText = builtins.readFile ../modules/codex-desktop/codex-desktop.nix;
  commonText = builtins.readFile ../modules/home/common.nix;
  bundlePath = /home/hyjing/Code/codex-app;

  fileChecks =
    lib.assertMsg (lib.hasInfix "codex-desktop-nixos" moduleText)
    "codex-desktop module must consume the codex-desktop-nixos flake input"
    && lib.assertMsg (lib.hasInfix "pkgs.codex" moduleText)
    "codex-desktop module must install the codex CLI from nixpkgs"
    && lib.assertMsg (lib.hasInfix "./bundle.nix" moduleText)
    "codex-desktop module must share the bundle-usability predicate via ./bundle.nix"
    && lib.assertMsg (lib.hasInfix "missingArtifacts" moduleText)
    "codex-desktop module must gate the Electron wrapper on bundle artifact completeness (a half-synced bundle must never reach a derivation src)"
    && lib.assertMsg (lib.hasInfix "../codex-desktop/codex-desktop.nix" commonText)
    "modules/home/common.nix must import ../codex-desktop/codex-desktop.nix";

  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    cdx = hm.programs."codex-desktop" or null;
    codexNames = builtins.filter (n: lib.hasPrefix "codex-" n) (builtins.map (p: p.name or "") (hm.home.packages or []));
    hasCli = builtins.any (n: !lib.hasPrefix "codex-desktop-nixos" n) codexNames;
    hasDesktop = builtins.any (n: lib.hasPrefix "codex-desktop-nixos" n) codexNames;
    bundleHere = bundleCheck.usable bundlePath;
  in
    lib.assertMsg (cdx != null && cdx.enable == true)
    "${name}: programs.codex-desktop must be enabled"
    && lib.assertMsg (builtins.toString cdx.bundlePath == builtins.toString bundlePath)
    "${name}: programs.codex-desktop.bundlePath must be the shared default (~/Code/codex-app)"
    && lib.assertMsg hasCli
    "${name}: codex CLI (pkgs.codex) must be in home.packages"
    && lib.assertMsg (if bundleHere then hasDesktop else !hasDesktop)
    "${name}: codex-desktop wrapper presence must track bundle *usability* (complete artifacts present) at ${toString bundlePath} (usable: ${if bundleHere then "yes" else "no"}, wrapper installed: ${if hasDesktop then "yes" else "no"})";

  ok =
    fileChecks
    && builtins.foldl'
    (acc: host: acc && lib.assertMsg (assertHost host host.config.networking.hostName) "${host.config.networking.hostName} 18-codex-desktop check failed")
    true
    (lib.attrValues hosts);
in
  c.runCheck "18-codex-desktop" ok
