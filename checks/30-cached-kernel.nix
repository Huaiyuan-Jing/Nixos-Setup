{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  cached = inputs.chaotic.legacyPackages.x86_64-linux.linuxPackages_cachyos-lto.kernel;
  assertHost = host: name: let
    cfg = host.config;
    kernel = cfg.boot.kernelPackages.kernel;
  in
    lib.assertMsg (kernel.drvPath == cached.drvPath)
    "${name}: use the unmodified Chaotic cachyos-lto kernel to preserve binary-cache identity"
    && lib.assertMsg (kernel.cachyConfig.mArch == null)
    "${name}: the shared kernel must use the generic x86-64 target"
    && lib.assertMsg (lib.versionAtLeast kernel.version "6.17")
    "${name}: Framework Core Ultra Series 3 requires Linux 6.17 or newer"
    && lib.assertMsg (lib.elem "https://nyx-cache.chaotic.cx/" cfg.nix.settings.substituters)
    "${name}: the Chaotic binary cache must be enabled";
in
  c.mkHostCheck "30-cached-kernel" assertHost (lib.attrValues hosts)
