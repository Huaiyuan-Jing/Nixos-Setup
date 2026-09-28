# checks/21-no-deprecated-nix-path.nix
# Pins the fix for the `nix.nixPath' deprecation warning: chaotic's nyx-registry
# module still defines the renamed option, so flake.nix no longer imports
# chaotic.nixosModules.default (nyx-overlay + nyx-cache only) and declares the
# registry entry itself. Neither host may define nix.nixPath again, and what
# those modules were imported for (overlay, cache, registry) must stay wired.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name:
    lib.assertMsg (!host.options.nix.nixPath.isDefined)
    "${name}: nix.nixPath must not be defined (deprecated; do not re-import chaotic's nyx-registry)"
    && lib.assertMsg (host.config.nix.registry ? chaotic)
    "${name}: the chaotic flake registry entry must stay configured"
    && lib.assertMsg (lib.elem "https://nyx-cache.chaotic.cx/" host.config.nix.settings.substituters)
    "${name}: the chaotic binary cache must stay configured";
in
  c.mkHostCheck "21-no-deprecated-nix-path" assertHost (lib.attrValues hosts)
