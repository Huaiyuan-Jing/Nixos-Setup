{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  vendored = pkgs.callPackage ../pkgs/piliplus/package.nix {};
  hasVendored = host: let
    installed = host.config.home-manager.users.hyjing.home.packages;
    got = lib.findFirst (p: p ? pname && p.pname == "piliplus") null installed;
    ok = got != null && (got.version or "") == (vendored.version or "");
  in
    lib.assertMsg ok
    "${host.config.networking.hostName}: piliplus is not the vendored release (got ${
      if got == null
      then "nothing"
      else got.version or "?"
    }, expected ${vendored.version})";
  ok =
    lib.assertMsg (builtins.match "2\\.1\\.3" (vendored.version or "") != null)
    "vendored piliplus version drifted from 2.1.3 (${vendored.version})"
    && builtins.all hasVendored (lib.attrValues hosts);
in
  c.runCheck "14-piliplus" ok
