# modules/opencode/opencode.nix
# Declarative opencode baseline shared by both hosts.
#
# The model-routing architecture (per-host proxy + custom agent zoo pinned to
# the reasoning/coding/quick proxy aliases) is removed (ADR 0007 superseded by
# ADR 0008). opencode is now a SINGLE default agent: the
# generated config adds only recoverable output previews, shared workflow
# instructions, Superpowers, the two pinned sidebar plugins (user-message
# timeline + project sessions), the usage panel and plan_usage tool, and the OpenDesign GO
# Plus provider (no custom agents or pinned model). Native
# auth decides the model at runtime (`opencode auth login`; ChatGPT/Codex
# subscription first). No secret-shaped literal or provider key ever belongs in
# this file.
#
# Skills: Superpowers is loaded as a V2 plugin from its pinned repo directory;
# the plugin registers its skills and workflow bootstrap. The remaining packs
# live under ~/.config/opencode/skills: `matt` comes from the matt-skills input
# (github:mattpocock/skills, symlinked as the whole repo),
# `uiux` comes from the pinned uiux-skills input
# (github:nextlevelbuilder/ui-ux-pro-max-skill, its .claude/skills subtree),
# `archify` comes from the pinned archify-skills input (github:tt-a1i/archify,
# its archify/ subdir; its CLI runs on Node.js, installed in
# modules/home/common.nix). node_modules/ and package*.json stay per-host
# (build artifacts, gitignored by opencode itself).
#
# Model windows: OpenCode's built-in `opencode.provider.openai-context-caps`
# plugin caps ChatGPT OAuth sign-ins (GPT-6.1 Sol: 500k input; GPT-6 Astra:
# 272k input). Those upstream caps are left in force for every model; the
# former per-model `providers.openai.models` override that restored Sol's 1.05M
# catalog window was removed.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  # Published OpenCode 2 sidebar plugins. The npm tarball already contains the
  # built parts (`dist/index.js` or `dist/server.js` plus `dist/tui.js`), so it
  # is unpacked into a plain store directory and loaded like any local plugin
  # directory: OpenCode reads `package.json` `exports` and loads the server part
  # in `plugins`, which also advertises `tui: true` for the TUI part. Bump the
  # version and hash together; the tarball hash comes from
  # `nix store prefetch-file <tarball-url>`.
  npmPlugin = {
    pname,
    version,
    hash,
  }:
    pkgs.stdenvNoCC.mkDerivation {
      pname = "${pname}-plugin";
      inherit version;
      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/${pname}/-/${pname}-${version}.tgz";
        inherit hash;
      };
      nativeBuildInputs = [pkgs.gnutar pkgs.gzip];
      dontUnpack = true;
      dontConfigure = true;
      dontBuild = true;
      installPhase = ''
        runHook preInstall
        mkdir -p $out
        tar -xzf $src --strip-components=1 -C $out
        runHook postInstall
      '';
    };
  userTimeline = npmPlugin {
    pname = "opencode-user-timeline";
    version = "0.2.4";
    hash = "sha256-gyNxhWRV2rnsoT9NoycYfCHdwU40X+DEsyOz7+oN/kk=";
  };
  sessionsSidebar = npmPlugin {
    pname = "opencode-sessions-sidebar";
    version = "0.2.0";
    hash = "sha256-huxW10qX7TKowIM9U2xFiLYx7FwYWfNFBlI238kmpAg=";
  };
  vela = pkgs.callPackage ./vela.nix {};
  discovery = pkgs.runCommand "opendesign-discovery-plugin" {} ''
    mkdir -p "$out/opendesign" "$out/usage"
    cp ${./opendesign}/{models,cache}.mjs "$out/opendesign/"
    cp ${./usage}/{opendesign,reset}.mjs "$out/usage/"
    substitute ${./opendesign/index.ts} "$out/opendesign/index.ts" \
      --replace-fail '@vela@' '${vela}/bin/vela'
  '';
  usage = pkgs.runCommand "opencode-usage-plugin" {} ''
    mkdir -p "$out"
    cp ${./usage}/{rpc.ts,claude.mjs,codex.mjs,opendesign.mjs,providers.mjs,panel.mjs,reset.mjs,report.mjs,tool.mjs} "$out/"
    for entry in index.ts tui.tsx; do
      substitute "${./usage}/$entry" "$out/$entry" \
        --replace-fail '@vela@' '${vela}/bin/vela'
    done
  '';
in {
  # The only OpenCode CLI: nixpkgs' from-source build (v2). Since 2.3 it runs
  # agent shell commands under a persistent daemon (`opencode-pty`), a
  # dynamically linked glibc binary whose interpreter is
  # `/lib64/ld-linux-x86-64.so.2`; it execs only because `programs.nix-ld` is
  # enabled (modules/system/apps.nix). Without it the server retries the start
  # on every command, then logs `process daemon unavailable; spawning shell
  # command instead` and spawns the shell itself.
  # nixpkgs' wrapper disables auto-update, puts ripgrep on PATH and supplies
  # the LD_LIBRARY_PATH its bundled native modules need (see README.md for
  # the manual probe).
  # `modules/zsh/zshrc.zsh` keeps `opencode`/`oc` bound to it
  # (TERM=xterm-256color for TUI compatibility).
  home.packages = [pkgs.opencode vela];

  # Normal startup retains locally installed plugins such as plugins/rtk.ts.
  xdg.configFile."opencode/opencode.jsonc" = {
    text = builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      # Upstream's local V2 install requires the directory containing index.js:
      # https://github.com/obra/superpowers/blob/v7.0.2/.opencode/INSTALL.md
      # The two sidebar plugins are local directories unpacked from their npm
      # tarballs; `plugin add` would rewrite this file on every switch.
      plugins = [
        "${inputs.superpowers}"
        "${userTimeline}"
        "${sessionsSidebar}"
        "${usage}"
        "${discovery}/opendesign"
      ];
      # Full output stays on disk; this limits only the initial context preview.
      tool_output = {
        max_lines = 1000;
        max_bytes = 32768;
      };
      instructions = ["${config.xdg.configHome}/opencode/token-economy.md"];
      providers.opendesign = {
        name = "OpenDesign GO Plus";
        env = ["OPENDESIGN_API_KEY"];
        package = "@opencode/ai/providers/openai-compatible";
        settings.baseURL = "https://amr-link.open-design.ai/v1";
        compatibility = {
          maxTokensField = "max_tokens";
          reasoningField = "reasoning_content";
        };
        # Static entries would bypass the plugin's workspace funding checks.
        models = {};
      };
    };
    force = true;
  };

  xdg.configFile."opencode/token-economy.md".source = ./token-economy.md;

  # Retire only the old per-host pin. Let the CLI preserve the rest of cli.json.
  home.activation.retireUsageLimits = lib.hm.dag.entryAfter ["linkGeneration"] ''
    oldPlugin='@mynameistito/opencode-usage-limits@1.3.9'
    if ${pkgs.gnugrep}/bin/grep -Fq "$oldPlugin" "${config.xdg.configHome}/opencode/cli.json" 2>/dev/null; then
      run ${pkgs.opencode}/bin/opencode plugin remove "$oldPlugin"
    fi
  '';

  xdg.configFile."opencode/skills/matt".source = inputs.matt-skills;
  xdg.configFile."opencode/skills/uiux".source = "${inputs.uiux-skills}/.claude/skills";
  xdg.configFile."opencode/skills/archify".source = "${inputs.archify-skills}/archify";
}
