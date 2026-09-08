# modules/codex-desktop/bundle.nix
# Shared "is the local Codex Desktop bundle usable?" predicate, used by
# modules/codex-desktop/codex-desktop.nix (attach the Electron wrapper only when
# it answers yes) and checks/18-codex-desktop.nix (wrapper presence must track
# it). Mirrors the required-artifact checks of the upstream
# mwmdev/codex-desktop-nixos scripts/verify-local-bundle.sh.
#
# The bundle is runtime state (user-provided, Syncthing-synced between hosts),
# so this is an eval-time probe of the local filesystem — deliberately NOT part
# of the flake source. Gating on artifact *completeness* rather than mere
# directory existence keeps the mid-sync window (a half-arrived codex-app dir)
# from attaching the wrapper to a broken bundle, which would otherwise fail the
# build intermittently while the bundle is still being synced.
{lib}: let
  exists = p: builtins.pathExists p;
in rec {
  # List of required artifact paths that are currently missing (empty = usable).
  missingArtifacts = bundlePath: let
    base = toString bundlePath;
    marketplacePrimary = "${base}/resources/plugins/openai-bundled/.agents/plugins/marketplace.json";
    marketplaceAlt = "${base}/resources/app.asar.unpacked/plugins/openai-bundled/.agents/plugins/marketplace.json";
    required = [
      "${base}/electron"
      "${base}/resources/app.asar"
      "${base}/content/webview/index.html"
    ];
    marketplace =
      if exists marketplacePrimary
      then marketplacePrimary
      else marketplaceAlt;
  in
    builtins.filter (p: !exists p) (required ++ [marketplace]);

  usable = bundlePath: builtins.length (missingArtifacts bundlePath) == 0;
}
