{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    got = lib.findFirst (p: p ? pname && p.pname == "unrar") null hm.home.packages;
  in
    lib.assertMsg host.config.nixpkgs.config.allowUnfree
    "${name}: nixpkgs.config.allowUnfree is not enabled, so unrar cannot be installed"
    && lib.assertMsg (got != null)
    "${name}: unrar is not installed in home-manager"
    && lib.assertMsg (!got.meta.license.free)
    "${name}: unrar is no longer unfree; drop it from home.packages or this check";
in
  c.mkHostCheck "20-unfree-unrar" assertHost (lib.attrValues hosts)
