{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  chaoticPkgs = inputs.chaotic.legacyPackages.x86_64-linux;
  assertHost = host: name: let
    cfg = host.config;
    kernel = cfg.boot.kernelPackages.kernel;
    variant =
      if name == "desktop"
      then "linuxPackages_cachyos-lto-znver4"
      else "linuxPackages_cachyos-lto";
    cached = chaoticPkgs.${variant}.kernel;
    march =
      if name == "desktop"
      then "ZEN4"
      else null;
  in
    lib.assertMsg (kernel.drvPath == cached.drvPath)
    "${name}: use unmodified Chaotic ${variant} to preserve binary-cache identity"
    && lib.assertMsg (kernel.cachyConfig.mArch == march)
    "${name}: only desktop uses ZEN4; all other hosts use the generic x86-64 target"
    && lib.assertMsg (lib.versionAtLeast kernel.version "6.17")
    "${name}: Framework Core Ultra Series 3 requires Linux 6.17 or newer"
    && lib.assertMsg (lib.elem "https://nyx-cache.chaotic.cx/" cfg.nix.settings.substituters)
    "${name}: the Chaotic binary cache must be enabled";
in
  c.mkHostCheck "30-cached-kernel" assertHost (lib.attrValues hosts)
