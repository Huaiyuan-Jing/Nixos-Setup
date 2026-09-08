# modules/opencode/opencode.nix
# Declarative opencode baseline shared by both hosts.
#
# The model-routing architecture (per-host proxy + custom agent zoo pinned to
# the reasoning/coding/quick proxy aliases) is removed (ADR 0007 superseded by
# ADR 0008). opencode is now a SINGLE default agent: the
# generated config is minimal (no provider, no custom agent definitions, no
# pinned model), so opencode's native per-host auth decides the model at
# runtime (`opencode auth login`; ChatGPT/Codex subscription first). No
# secret-shaped literal or provider key ever belongs in this file.
#
# Skills: ~/.config/opencode/skills is single-sourced too — `matt` comes from
# the pinned matt-skills flake input (github:mattpocock/skills), `uiux` comes
# from the pinned uiux-skills input (github:nextlevelbuilder/ui-ux-pro-max-skill,
# its .claude/skills subtree). node_modules/ and package*.json stay per-host
# (build artifacts, gitignored by opencode itself).
{
  inputs,
  ...
}: {
  xdg.configFile."opencode/opencode.jsonc" = {
    text = builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      plugin = ["@dualityinstitute/entangle@0.1.2"];
    };
    force = true;
  };

  xdg.configFile."opencode/skills/matt".source = inputs.matt-skills;
  xdg.configFile."opencode/skills/uiux".source = "${inputs.uiux-skills}/.claude/skills";
}
