# Temporary compatibility guard: remove with the exception once Lutris drops GTK2.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    hostPkgs = host.pkgs;
    lutris = lib.findFirst (p: lib.getName p == "lutris") null host.config.home-manager.users.hyjing.home.packages;
    unrelatedBroken = hostPkgs.runCommand "lutris-gtk2-unrelated-broken" {
      meta.broken = true;
    } "touch $out";
  in
    lib.assertMsg (lutris != null && (builtins.tryEval lutris.drvPath).success)
    "${name}: Lutris and its FHS game runtime must still evaluate"
    && lib.assertMsg ((hostPkgs.config.problems.handlers."gtk+".broken or null) == "warn")
    "${name}: the GTK2 compatibility exception must retain its warning"
    && lib.assertMsg (builtins.all (p: (builtins.tryEval p.gtk2.drvPath).success) [hostPkgs hostPkgs.pkgsi686Linux])
    "${name}: Lutris needs both 64-bit and 32-bit GTK2 runtimes"
    && lib.assertMsg (!(hostPkgs.config.allowBroken or false) && !(builtins.tryEval unrelatedBroken.drvPath).success)
    "${name}: unrelated broken packages must remain blocked";
in
  c.mkHostCheck "36-lutris-gtk2" assertHost (lib.attrValues hosts)
