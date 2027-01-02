{
  config,
  lib,
  pkgs,
  ...
}: let
  # Share the OpenDesign coverage check and workspace lookup with the OpenCode plugin.
  plans = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ./plans.ts
      ./models.mjs
      ../opencode/opendesign/models.mjs
      ../opencode/usage/opendesign.mjs
    ];
  };
  skills = lib.filterAttrs (path: _: lib.hasPrefix "opencode/skills/" path) config.xdg.configFile;
in {
  # Pi owns auth.json, settings.json and its sessions in ~/.pi/agent.
  home.packages = [pkgs.pi-coding-agent];
  home.file =
    {
      ".pi/agent/APPEND_SYSTEM.md".source = ../opencode/token-economy.md;
      # Re-export from the store, where the relative imports resolve.
      ".pi/agent/extensions/plans.ts".text = ''
        export { default } from "${plans}/pi/plans.ts";
      '';
    }
    // lib.mapAttrs' (path: skill:
      lib.nameValuePair ".pi/agent/${lib.removePrefix "opencode/" path}" {inherit (skill) source;})
    skills;
}
