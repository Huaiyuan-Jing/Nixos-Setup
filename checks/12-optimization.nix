# checks/12-optimization.nix
# Pins the userspace optimization decision (ADR-0005): the nativePackages list
# must equal the declared allowlist, and every listed package's derivation must
# carry -O3 -march=native. Adding a package without updating the allowlist, or
# losing the flags, trips this check.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  allowlist = ["zstd"];
  flagList = f:
    if builtins.isList f then f else [f];
  pkgOk = p: let
    flags = flagList (p.NIX_CFLAGS_COMPILE or []);
  in
    lib.elem "-O3" flags && lib.elem "-march=native" flags;
  assertHost = host: name: let
    declared = builtins.sort (a: b: a < b) host.config.optimization.nativePackages;
  in
    lib.assertMsg (declared == (builtins.sort (a: b: a < b) allowlist))
    "${name}: optimization.nativePackages diverged from the pinned allowlist"
    && lib.assertMsg (builtins.all (n: pkgOk host.pkgs.${n}) host.config.optimization.nativePackages)
    "${name}: a listed package is missing -O3 -march=native";
in
  c.mkHostCheck "12-optimization" assertHost (lib.attrValues hosts)
