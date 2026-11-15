{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    snapper = host.config.services.snapper;
    timelineConfigs =
      lib.filterAttrs (_: cfg: cfg.TIMELINE_CREATE) snapper.configs;
  in
    lib.assertMsg (timelineConfigs == {})
    "${name}: automatic snapper timeline snapshots are enabled for ${lib.concatStringsSep ", " (lib.attrNames timelineConfigs)}"
    && lib.assertMsg (!snapper.snapshotRootOnBoot)
    "${name}: snapper must not take an automatic root snapshot on boot";
in
  c.mkHostCheck "41-no-auto-snapshots" assertHost (lib.attrValues hosts)
