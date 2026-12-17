{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  matt = "${inputs.matt-skills}/skills";
  uiux = "${inputs.uiux-skills}/.claude/skills";

  # Only extend transcript clicks; auth and other browser flows stay HTTP-only.
  opencode = pkgs.opencode.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      cp ${./local-link.mjs} packages/tui/src/ui/local-link.mjs
      substituteInPlace packages/tui/src/app.tsx \
        --replace-fail 'import { clickedLink } from "./ui/link"' \
          'import { clickedLink } from "./ui/link"
      import { openLink } from "./ui/local-link.mjs"' \
        --replace-fail 'if (url) return void openUrl(url).catch(toast.error)' \
          'if (url) return void openLink(url, location.ref?.directory, openUrl).catch(toast.error)'
    '';
  });

  # Published packages include both server and TUI builds. Pin the tarball
  # with `nix store prefetch-file <tarball-url>`.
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
  imports = [./memory];
  home.packages = [opencode vela];

  # Skip global and project .claude/skills discovery, retaining CLAUDE.md.
  home.sessionVariables.OPENCODE_DISABLE_CLAUDE_CODE_SKILLS = "1";

  # Share the theme without taking ownership of the CLI's writable preferences.
  xdg.configFile."opencode/themes/claude-ember.json".source = ./claude-ember.json;
  # Home Manager places session variable values inside double quotes.
  home.sessionVariables.OPENCODE_CLI_CONFIG_CONTENT = lib.escape ["\""] (builtins.toJSON {
    theme = {
      name = "claude-ember";
      mode = "system";
    };
  });

  xdg.configFile."opencode/opencode.jsonc" = {
    text = builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      plugins = [
        "${userTimeline}"
        "${sessionsSidebar}"
        "${usage}"
        "${discovery}/opendesign"
        "${./memory/plugin}"
      ];
      commands.memory = {
        description = "Manage memory: status, list, search, show, save, correct, forget, restore, pause, resume, dream";
        template = "Use the memory tool for this request (default: list). Report the actual result briefly. Request: $ARGUMENTS";
      };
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
      run ${opencode}/bin/opencode plugin remove "$oldPlugin"
    fi
  '';

  # Link each complete skill (including tools and references) by its public ID.
  xdg.configFile."opencode/skills/codebase-design".source = "${matt}/engineering/codebase-design";
  xdg.configFile."opencode/skills/domain-modeling".source = "${matt}/engineering/domain-modeling";
  xdg.configFile."opencode/skills/prototype".source = "${matt}/engineering/prototype";
  xdg.configFile."opencode/skills/research".source = "${matt}/engineering/research";
  xdg.configFile."opencode/skills/grilling".source = "${matt}/productivity/grilling";
  xdg.configFile."opencode/skills/writing-for-agents".source = "${matt}/productivity/writing-for-agents";
  xdg.configFile."opencode/skills/ui-ux-pro-max".source = "${uiux}/ui-ux-pro-max";
  xdg.configFile."opencode/skills/ui-styling".source = "${uiux}/ui-styling";
  xdg.configFile."opencode/skills/archify".source = "${inputs.archify-skills}/archify";
}
