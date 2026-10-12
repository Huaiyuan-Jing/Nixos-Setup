# Public seams: every host's Home Manager packages and the installed CLI.
{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  packageFor = system: inputs.llm-agents.packages.${system}.opencode2;
  assertHost = host: name: let
    home = host.config.home-manager.users.hyjing;
    expected = packageFor host.pkgs.stdenv.hostPlatform.system;
  in
    lib.assertMsg (lib.any (p: p.drvPath == expected.drvPath) home.home.packages)
    "${name}: Home Manager must install opencode2 from the locked llm-agents input";
  opencode2 = packageFor pkgs.stdenv.hostPlatform.system;
in
  (c.mkHostCheck "25-opencode2" assertHost (lib.attrValues hosts)).overrideAttrs {
    buildCommand = ''
      export HOME="$TMPDIR/home"
      export XDG_CONFIG_HOME="$HOME/.config"
      export XDG_DATA_HOME="$HOME/.local/share"
      export XDG_CACHE_HOME="$HOME/.cache"
      export XDG_STATE_HOME="$HOME/.local/state"
      mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"
      version="$(${pkgs.coreutils}/bin/timeout 30s ${lib.getExe opencode2} --version)"
      printf '%s\n' "$version"
      test "$version" = ${lib.escapeShellArg "opencode v${opencode2.version}"}
      touch "$out"
    '';
  }
