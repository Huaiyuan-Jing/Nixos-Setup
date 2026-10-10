# checks/21-no-deprecated-nix-path.nix
# Pins the explicit registry wiring that avoided a nix.nixPath deprecation
# warning from chaotic's nyx-registry. Current nixpkgs defines nix.nixPath
# normally (including upstream defaults), so isDefined is not a deprecation
# signal. Check actual warnings and keep nyx-registry out of the module graph;
# the explicit registry entry and binary cache must stay wired.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name:
    lib.assertMsg (!(lib.any (lib.hasInfix "nix.nixPath") host.config.warnings))
    "${name}: nix.nixPath evaluation warnings must not recur"
    && lib.assertMsg (!(host.options ? chaotic.nyx.registry.enable))
    "${name}: do not re-import chaotic's nyx-registry; keep the registry entry explicit"
    && lib.assertMsg (host.config.nix.registry ? chaotic)
    "${name}: the chaotic flake registry entry must stay configured"
    && lib.assertMsg (lib.elem "https://nyx-cache.chaotic.cx/" host.config.nix.settings.substituters)
    "${name}: the chaotic binary cache must stay configured";
in
  c.mkHostCheck "21-no-deprecated-nix-path" assertHost (lib.attrValues hosts)
