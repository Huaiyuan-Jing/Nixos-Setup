# modules/system/optimization.nix
# The userspace optimization surface, declared once: nativePackages lists the
# packages rebuilt with -O3 -march=native, and the overlay consumes it. The
# 12-optimization flake check pins the list and the flags against it.
{
  config,
  lib,
  ...
}: let
  cfg = config.optimization;
  flags = old:
    (if builtins.isList old then old else [old]) ++ ["-O3" "-march=native"];
in {
  options.optimization.nativePackages = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = ["zstd"];
    description = "Packages rebuilt with -O3 -march=native.";
  };
  config.nixpkgs.overlays = [
    (final: prev:
      builtins.listToAttrs (map (name: {
        inherit name;
        value =
          prev.${name}.overrideAttrs
          (old: {
            NIX_CFLAGS_COMPILE = flags (old.NIX_CFLAGS_COMPILE or []);
          });
      }) cfg.nativePackages))
  ];
}
