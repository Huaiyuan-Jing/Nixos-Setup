# Horizon (Minecraft: Java Edition rewritten in Rust) launcher, installed from
# the pinned `horizon` flake input. The launcher prepares Mojang's files at
# runtime; no game files live in the store.
{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  system = pkgs.stdenv.hostPlatform.system;
  launcher = inputs.horizon.packages.${system}.default;
  # The in-app updater is disabled inside the FHS wrapper's profile; that
  # export lives in the built rootfs, so pin it at evaluation time by reading
  # the pinned input's flake (nix flake check --no-build is the repo's gate).
  noSelfUpdate = "HORIZON_LAUNCHER_NO_SELF_UPDATE=1";
  upstreamFlake = builtins.readFile (inputs.horizon.outPath + "/flake.nix");
  assertHost = host: name: let
    installed = host.config.home-manager.users.hyjing.home.packages;
  in
    lib.assertMsg (lib.hasInfix noSelfUpdate upstreamFlake)
    "${name}: the pinned horizon flake must keep disabling the launcher's in-app updater (${noSelfUpdate})"
    && lib.assertMsg (lib.getName launcher == "horizon-launcher")
    "${name}: the horizon flake must provide the launcher package"
    && lib.assertMsg ((launcher.meta.mainProgram or null) == "horizon-launcher")
    "${name}: the launcher package must expose the horizon-launcher program"
    && lib.assertMsg (launcher.passthru ? unwrapped)
    "${name}: the launcher must keep upstream's FHS wrapper"
    && lib.assertMsg (builtins.elem launcher installed)
    "${name}: home.packages must install inputs.horizon.packages.${system}.default"
    && lib.assertMsg (builtins.tryEval launcher.drvPath).success
    "${name}: the Horizon launcher must evaluate for ${system}";
in
  c.mkHostCheck "39-horizon" assertHost (lib.attrValues hosts)
