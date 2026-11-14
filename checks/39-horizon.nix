# Horizon (Minecraft: Java Edition rewritten in Rust) launcher, installed from
# the official Linux release. Sign-in needs Horizon's Azure client ID, which
# upstream only bakes into release builds (docs/microsoft-account.md), so the
# official artifact is wrapped here instead of building the launcher from
# source. The launcher downloads Mojang's files at runtime; no game files live
# in the store.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  # Bump together with modules/horizon/horizon.nix.
  expectedVersion = "0.2.65";
  assertHost = host: name: let
    installed = host.config.home-manager.users.hyjing.home.packages;
    launcher = lib.findFirst (p: lib.getName p == "horizon-launcher") {} installed;
    sysctl = host.config.boot.kernel.sysctl;
    off = key: let
      v = sysctl.${key} or "1";
    in
      v == "0" || v == 0;
  in
    lib.assertMsg ((launcher.version or null) == expectedVersion)
    "${name}: the launcher must be the official ${expectedVersion} release (sign-in needs its Azure client ID)"
    && lib.assertMsg ((launcher.meta.mainProgram or null) == "horizon-launcher")
    "${name}: the launcher package must expose the horizon-launcher program"
    && lib.assertMsg (launcher.passthru ? unwrapped)
    "${name}: the launcher must keep the FHS wrapper"
    # The wrapper is a bwrap/FHS environment: it needs unprivileged user
    # namespaces, which the sysctl hardening baseline must not disable.
    && lib.assertMsg (!(off "user.max_user_namespaces" || off "kernel.unprivileged_userns_clone"))
    "${name}: the Horizon FHS runtime needs unprivileged user namespaces (user.max_user_namespaces)";
in
  c.mkHostCheck "39-horizon" assertHost (lib.attrValues hosts)
