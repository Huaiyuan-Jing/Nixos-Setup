# Public seam: the effective Home Manager config on every host.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    home = host.config.home-manager.users.hyjing;
  in
    lib.assertMsg home.programs.hermes-agent.enable
    "${name}: the hermes CLI must be installed"
    && lib.assertMsg (!home.services.hermes-agent.enable)
    "${name}: Hermes background services stay opt-in for the CLI-only install"
    && lib.assertMsg (!home.programs.hermes-agent.desktop.enable)
    "${name}: Hermes Desktop stays opt-in"
    && lib.assertMsg (home.home.sessionVariables.HERMES_HOME == "${home.home.homeDirectory}/.hermes")
    "${name}: Hermes state must live in ~/.hermes";
in
  c.mkHostCheck "18-hermes" assertHost (lib.attrValues hosts)
