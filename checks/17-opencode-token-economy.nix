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
  opencode = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2;
  solWindow = {
    limit = {
      context = 1050000;
      input = 922000;
      output = 128000;
    };
  };
  expectedProviders = {
    openai.models = {
      "gpt-6.1-sol" = solWindow;
      "gpt-6.1-sol-fast" = solWindow;
      "gpt-6.1-sol-ultrafast" = solWindow;
    };
  };
  assertHost = host: name: let
    home = host.config.home-manager.users.hyjing;
    # fromJSON needs context-free text. Only strip it for these assertions;
    # `generated` retains the plugin's store dependency for the runtime check.
    oc = builtins.fromJSON (builtins.unsafeDiscardStringContext home.xdg.configFile."opencode/opencode.jsonc".text);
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
    && lib.assertMsg ((oc.providers or {}) == expectedProviders)
    "${name}: only GPT-6.1 Sol may restore the 1.05M catalog window"
    && lib.assertMsg (builtins.attrNames oc == ["$schema" "instructions" "plugins" "providers" "tool_output"])
    "${name}: only Superpowers, token economy and the Sol long-context override may extend native defaults"
    && lib.assertMsg ((oc.instructions or []) == ["${home.xdg.configHome}/opencode/token-economy.md"])
    "${name}: OpenCode must load the shared token-economy instructions"
    && lib.assertMsg (home.xdg.configFile ? "opencode/token-economy.md")
    "${name}: the instruction file must be deployed alongside the config";
in
  (c.mkHostCheck "17-opencode-token-economy" assertHost (lib.attrValues hosts)).overrideAttrs {
    buildCommand = ''
      ${pkgs.python3}/bin/python3 ${./opencode-runtime.py} ${generated} \
        ${opencode}/bin/opencode2
      touch "$out"
    '';
  }
