{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    cfg = host.config;
    hm = cfg.home-manager.users.hyjing;
    packages = cfg.environment.systemPackages ++ hm.home.packages;
  in
    lib.assertMsg (!hm.programs.helix.enable)
    "${name}: Helix must remain uninstalled"
    && lib.assertMsg (!(lib.any (p: lib.hasPrefix "helix" (lib.getName p)) packages))
    "${name}: Helix and its custom grammar must not be installed"
    && lib.assertMsg (!(lib.any (entry: lib.hasPrefix "helix/" entry.target) (lib.attrValues hm.xdg.configFile)))
    "${name}: Helix configuration and runtime files must not be deployed";
in
  c.mkHostCheck "15-no-helix" assertHost (lib.attrValues hosts)
