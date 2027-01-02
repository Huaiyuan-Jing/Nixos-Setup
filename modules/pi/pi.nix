{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  matt = "${inputs.matt-skills}/skills";
  uiux = "${inputs.uiux-skills}/.claude/skills";
  plans = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [./plans.ts ./models.mjs ./plan-usage.mjs ./usage.mjs];
  };
  # Pi starts on a Kimi model without this.
  settings = pkgs.writeText "pi-settings.json" (builtins.toJSON {
    defaultProvider = "opencode-go";
    defaultModel = "deepseek-v4.1-flash";
  });
in {
  home.packages = [
    pkgs.pi-coding-agent
    (pkgs.callPackage ./vela.nix {})
    (pkgs.writeShellScriptBin "plan-usage" ''exec ${pkgs.nodejs}/bin/node ${plans}/plan-usage.mjs "$@"'')
  ];

  # Pi owns auth.json, settings.json and its sessions in the same directory.
  home.file = lib.mapAttrs' (path: source: lib.nameValuePair ".pi/agent/${path}" {inherit source;}) {
    "APPEND_SYSTEM.md" = ./token-economy.md;
    # Re-export from the store, where the relative imports resolve.
    "extensions/plans.ts" = builtins.toFile "plans.ts" ''export { default } from "${plans}/plans.ts";'';
    "skills/codebase-design" = "${matt}/engineering/codebase-design";
    "skills/prototype" = "${matt}/engineering/prototype";
    "skills/research" = "${matt}/engineering/research";
    "skills/writing-for-agents" = "${matt}/productivity/writing-for-agents";
    "skills/ui-ux-pro-max" = "${uiux}/ui-ux-pro-max";
    "skills/ui-styling" = "${uiux}/ui-styling";
  };

  # Seed two files once and never touch them again.
  home.activation.seedPi = lib.hm.dag.entryAfter ["linkGeneration"] ''
    seed() {
      if [[ -f "$1" && ! -e "$2" ]]; then run install -Dm600 "$1" "$2"; fi
    }
    seed ${settings} "$HOME/.pi/agent/settings.json"
    # Delete this line once both hosts have switched.
    seed "${config.xdg.configHome}/opencode/opendesign-workspace" "${config.xdg.configHome}/opendesign/workspace"
  '';
}
