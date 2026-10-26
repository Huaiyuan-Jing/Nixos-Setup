# modules/opencode/opencode.nix
# Declarative opencode baseline shared by both hosts.
#
# The model-routing architecture (per-host proxy + custom agent zoo pinned to
# the reasoning/coding/quick proxy aliases) is removed (ADR 0007 superseded by
# ADR 0008). opencode is now a SINGLE default agent: the
# generated config adds only recoverable output previews, shared workflow
# instructions and the Sol-only context window below (no custom provider,
# agents or pinned model). Native auth decides the model at
# runtime (`opencode auth login`; ChatGPT/Codex subscription first). No
# secret-shaped literal or provider key ever belongs in this file.
#
# Skills: ~/.config/opencode/skills is single-sourced too — `agent-skills`
# comes from the pinned agent-skills flake input (github:addyosmani/agent-skills,
# symlinked as the whole repo so skills resolve their shared references/ and
# agents/ material), `matt` comes from the pinned matt-skills input
# (github:mattpocock/skills, also symlinked as the whole repo),
# `uiux` comes from the pinned uiux-skills input
# (github:nextlevelbuilder/ui-ux-pro-max-skill, its .claude/skills subtree),
# `archify` comes from the pinned archify-skills input (github:tt-a1i/archify,
# its archify/ subdir; its CLI runs on Node.js, installed in
# modules/home/common.nix). node_modules/ and package*.json stay per-host
# (build artifacts, gitignored by opencode itself).
#
# ChatGPT OAuth context caps: OpenCode's built-in
# `opencode.provider.openai-context-caps` plugin lowers OpenAI model windows
# for ChatGPT sign-ins (GPT-6.1 Sol: 500k input; GPT-6 Astra: 272k input).
# The per-model limit override below restores the catalog 1.05M window for
# GPT-6.1 Sol only. Astra keeps the upstream cap because its long-context
# price is 5–10x Sol's. Set both `context` and `input` (compaction may prefer
# either) and keep input at the verified 922k backend ceiling.
{
  config,
  inputs,
  pkgs,
  ...
}: let
  solWindow = {
    limit = {
      context = 1050000;
      input = 922000;
      output = 128000;
    };
  };
  solModelIds = [
    "gpt-6.1-sol"
    "gpt-6.1-sol-fast"
    "gpt-6.1-sol-ultrafast"
  ];
in {
  # The only OpenCode CLI. Upstream names the v2 executable `opencode2`; the
  # nixpkgs `opencode` was removed, and `modules/zsh/zshrc.zsh` binds
  # `opencode`/`oc` to this binary (TERM=xterm-256color for TUI compatibility).
  home.packages = [inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2];

  # Normal startup retains locally installed plugins such as plugins/rtk.ts.
  xdg.configFile."opencode/opencode.jsonc" = {
    text = builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      # Full output stays on disk; this limits only the initial context preview.
      tool_output = {
        max_lines = 1000;
        max_bytes = 32768;
      };
      instructions = ["${config.xdg.configHome}/opencode/token-economy.md"];
      providers.openai.models = builtins.listToAttrs (
        map (id: {
          name = id;
          value = solWindow;
        })
        solModelIds
      );
    };
    force = true;
  };

  xdg.configFile."opencode/token-economy.md".source = ./token-economy.md;

  xdg.configFile."opencode/skills/agent-skills".source = inputs.agent-skills;
  xdg.configFile."opencode/skills/matt".source = inputs.matt-skills;
  xdg.configFile."opencode/skills/uiux".source = "${inputs.uiux-skills}/.claude/skills";
  xdg.configFile."opencode/skills/archify".source = "${inputs.archify-skills}/archify";
}
