# Public seam: the effective Home Manager config on every host.
{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  firstHome = (lib.head (lib.attrValues hosts)).config.home-manager.users.hyjing;
  generated = pkgs.writeText "opencode-check.json" firstHome.xdg.configFile."opencode/opencode.jsonc".text;
  opencode = inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.default;
  assertHost = host: name: let
    home = host.config.home-manager.users.hyjing;
    oc = builtins.fromJSON home.xdg.configFile."opencode/opencode.jsonc".text;
  in
    lib.assertMsg (!(home.home.sessionVariables ? OPENCODE_PURE))
    "${name}: ordinary opencode startup must allow the existing RTK plugin without a pure-mode environment variable"
    && lib.assertMsg ((oc.plugin or []) == [])
    "${name}: locally discovered plugins must not be registered a second time"
    && lib.assertMsg (
      (oc.tool_output or {})
      == {
        max_lines = 1000;
        max_bytes = 32768;
      }
    )
    "${name}: use recoverable tool previews (1000 lines / 32 KiB)"
    && lib.assertMsg (builtins.attrNames oc == ["$schema" "instructions" "tool_output"])
    "${name}: token economy must preserve native models, reasoning, tools, skills and compaction defaults"
    && lib.assertMsg ((oc.instructions or []) == ["${home.xdg.configHome}/opencode/token-economy.md"])
    "${name}: OpenCode must load the shared token-economy instructions"
    && lib.assertMsg (home.xdg.configFile ? "opencode/token-economy.md")
    "${name}: the instruction file must be deployed alongside the config";
in
  (c.mkHostCheck "17-opencode-token-economy" assertHost (lib.attrValues hosts)).overrideAttrs {
    buildCommand = ''
      ${pkgs.python3}/bin/python3 ${./opencode-runtime.py} ${generated} \
        ${opencode}/bin/opencode -v
      touch "$out"
    '';
  }
