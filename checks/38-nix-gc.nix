{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    gc = host.config.nix.gc;
  in
    lib.assertMsg gc.automatic
    "${name}: automatic Nix GC is disabled"
    && lib.assertMsg (gc.dates == ["weekly"])
    "${name}: run the Nix GC weekly (got ${lib.concatStringsSep ", " gc.dates})"
    && lib.assertMsg (gc.options == "--delete-older-than 14d")
    "${name}: keep a 14-day generation rollback window, got '${gc.options}'"
    && lib.assertMsg gc.persistent
    "${name}: the Nix GC timer must catch up on missed runs";
in
  c.mkHostCheck "38-nix-gc" assertHost (lib.attrValues hosts)
