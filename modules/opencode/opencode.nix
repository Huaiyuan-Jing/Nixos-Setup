# modules/opencode/opencode.nix
# Declarative opencode config — single source for both hosts (ADR 0007).
#
# Replaces the hand-written ~/.config/opencode/opencode.jsonc. The kimchi
# plugin/provider/agent are gone; agents now pin to the local LiteLLM proxy's
# alias models (reasoning / coding / quick). The built-in primary agent
# `build` is repurposed as the orchestrator (v1 has no default_agent, so
# overriding `build` is how you rebind the primary agent).
#
# The master key + baseURL must match modules/llm-router/llm-router.nix;
# checks/16-opencode-router.nix asserts they stay in agreement and that no
# secret-shaped literal lands in this generated file.
#
# Skills: ~/.config/opencode/skills is single-sourced too — `matt` comes from
# the pinned matt-skills flake input (github:mattpocock/skills), `uiux` comes
# from the pinned uiux-skills input (github:nextlevelbuilder/ui-ux-pro-max-skill,
# its .claude/skills subtree). node_modules/ and package*.json stay per-host
# (build artifacts, gitignored by opencode itself).
{
  lib,
  inputs,
  ...
}: let
  masterKey = "sk-local-llm-router"; # loopback-only, not a secret
  port = 8080; # must match llmRouter.port
  baseURL = "http://127.0.0.1:${builtins.toString port}/v1";

  mkModel = name: reasoning: {
    inherit name reasoning;
    limit = {
      context = 1000000;
      output = 64000;
    };
  };

  orchestratorPrompt = ''
    You are an orchestrating agent coordinating subagents on long development
    tasks. You plan, delegate, and verify — you do not do the heavy work
    yourself.

    - Match each subtask to the right subagent: planning, architecture,
      debugging, code review and security audit go to @planner or @reviewer;
      implementation, refactoring and tests go to @coder; lookups, summaries
      and codebase exploration go to @explore or @general.
    - Delegate by default. Use direct tool calls only for trivial single-file
      edits (under ~10 lines) or pure coordination.
    - Run independent subagents in parallel where possible.
    - Verify each delegation actually meets the requirement before finishing.
  '';

  agent = {
    build = {
      model = "litellm/coding";
      mode = "primary";
      description = "Orchestrator: plan, delegate to subagents, verify.";
      prompt = orchestratorPrompt;
    };
    planner = {
      model = "litellm/reasoning";
      mode = "subagent";
      description = "Planning, architecture, trade-off analysis. Produces plans, does not implement.";
      prompt = "You plan and design. Produce step-by-step plans, trade-off analysis and architecture decisions. Do not implement.";
    };
    coder = {
      model = "litellm/coding";
      mode = "subagent";
      description = "Implementation, refactoring, tests. Writes complete code following repo conventions.";
      prompt = "You implement, refactor and write tests. Follow existing repo conventions. Write complete code, no stubs. Run tests before completing.";
    };
    reviewer = {
      model = "litellm/reasoning";
      mode = "subagent";
      description = "Code review: correctness, security, performance, edge cases. Reports findings.";
      prompt = "You review code for correctness, security, performance and edge cases. Report findings; do not rewrite unless asked.";
    };
    explore = {
      model = "litellm/quick";
      mode = "subagent";
      description = "Fast codebase search and reading. Report findings concisely.";
    };
    general = {
      model = "litellm/quick";
      mode = "subagent";
      description = "General research and multi-step tasks.";
    };
    title = {
      model = "litellm/quick";
      mode = "subagent";
    };
    summary = {
      model = "litellm/quick";
      mode = "subagent";
    };
    compaction = {
      model = "litellm/quick";
      mode = "subagent";
    };
  };

  opencodeJson = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    provider = {
      litellm = {
        npm = "@ai-sdk/openai-compatible";
        options = {
          baseURL = baseURL;
          apiKey = masterKey;
        };
        models = {
          reasoning = mkModel "Reasoning (routed)" true;
          coding = mkModel "Coding (routed)" true;
          quick = mkModel "Quick (routed)" true;
        };
      };
    };
    agent = agent;
    small_model = "litellm/quick";
  };
in {
  xdg.configFile."opencode/opencode.jsonc" = {
    text = opencodeJson;
    force = true;
  };

  # Skills are non-machine-specific and shared identically across both hosts.
  # Both are pinned flake inputs (read-only store paths); `uiux` maps to the
  # upstream repo's .claude/skills subtree.
  xdg.configFile."opencode/skills/matt".source = inputs.matt-skills;
  xdg.configFile."opencode/skills/uiux".source = "${inputs.uiux-skills}/.claude/skills";
}
