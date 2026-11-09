# Public seam: every host loads Superpowers, the pinned sidebar plugins and the
# same pinned skill sources.
{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  sources = {
    "opencode/skills/matt" = toString inputs.matt-skills;
    "opencode/skills/uiux" = "${inputs.uiux-skills}/.claude/skills";
    "opencode/skills/archify" = "${inputs.archify-skills}/archify";
  };
  # Published TUI sidebar plugins ride in `plugins` next to Superpowers; they
  # load as local plugin directories, so their built parts are only inspectable
  # at build time. opencode-plugins.py pins both package versions and entry
  # points there and probes the running plugin registry.
  pluginCount = 3;
  pluginsOk = plugins:
    builtins.length plugins == pluginCount
    && builtins.head plugins == toString inputs.superpowers;
  # Providers enabled in the shared usage-limits plugin configuration. The
  # plugin reads credentials at runtime; only the enable list is declared.
  usageProviders = [
    "commandcode"
    "deepseek"
    "minimax"
    "moonshotai"
    "moonshotai-cn"
    "novita-ai"
    "opencode-go"
    "openrouter"
    "synthetic"
    "zai"
  ];
  firstHome = (lib.head (lib.attrValues hosts)).config.home-manager.users.hyjing;
  # Keeps the plugin store paths as dependencies for the runtime probe.
  generated = pkgs.writeText "opencode-plugins-check.json" firstHome.xdg.configFile."opencode/opencode.jsonc".text;
  opencode = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2;
  assertHost = host: name: let
    files = host.config.home-manager.users.hyjing.xdg.configFile;
    oc = builtins.fromJSON (builtins.unsafeDiscardStringContext files."opencode/opencode.jsonc".text);
    usage =
      if files ? "opencode/usage-limits.jsonc"
      then builtins.fromJSON (builtins.readFile files."opencode/usage-limits.jsonc".source)
      else {
        enabled = false;
        providers = {};
      };
    usageEnabled = builtins.filter (provider: provider.value.enabled or false)
      (lib.mapAttrsToList (provider: value: {inherit provider value;}) usage.providers);
    usageEnabledNames = map (provider: provider.provider) usageEnabled;
    usageHasSecrets = builtins.any (provider:
      provider.value ? apiKey)
    (lib.mapAttrsToList (provider: value: {inherit provider value;}) usage.providers);
  in
    lib.assertMsg (!(inputs ? agent-skills) && !(files ? "opencode/skills/agent-skills"))
    "${name}: Superpowers replaces the Addy input and skill symlink"
    && lib.assertMsg ((oc.plugins or []) != [] && pluginsOk oc.plugins)
    "${name}: load Superpowers and both pinned sidebar plugins as local directories with built TUI parts"
    && lib.assertMsg (
      !(files ? "opencode/skills/superpowers")
      && !(files ? "opencode/plugins/superpowers.js")
      && !(oc ? skills)
    )
    "${name}: Superpowers must register its own skills without legacy symlinks or manual skill paths"
    && lib.assertMsg (
      builtins.pathExists "${inputs.superpowers}/index.js"
      && builtins.pathExists "${inputs.superpowers}/skills/using-superpowers/SKILL.md"
      && lib.versionAtLeast (builtins.fromJSON (builtins.readFile "${inputs.superpowers}/package.json")).version "6.4.1"
    )
    "${name}: the pinned Superpowers source must support OpenCode V2 directory loading"
    && lib.assertMsg (
      lib.versionAtLeast inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2.version "2.0.4"
    )
    "${name}: Superpowers requires OpenCode V2 >= 2.0.4"
    && lib.assertMsg (
      files ? "opencode/usage-limits.jsonc"
      && usage.enabled
      && lib.sort (a: b: a < b) usageEnabledNames == lib.sort (a: b: a < b) usageProviders
      && !((usage.providers.qwen or {}).enabled or false)
      && !((usage.providers.alibaba-token-plan or {}).enabled or false)
      && (usage.providers.commandcode.authPath or "") == "~/.config/opencode/usage-limits-auth.json"
    )
    "${name}: usage-limits must enable exactly the declared provider set"
    && lib.assertMsg (!usageHasSecrets)
    "${name}: usage-limits.jsonc must not contain credentials"
    && lib.all (path:
      lib.assertMsg (builtins.hasAttr path files && toString files.${path}.source == sources.${path})
      "${name}: ${path} must use its pinned flake source")
    (builtins.attrNames sources)
    && lib.assertMsg (builtins.pathExists "${inputs.matt-skills}/skills/engineering/tdd/SKILL.md")
    "${name}: the Matt source must contain discoverable skills";
in
  (c.mkHostCheck "27-opencode-skills" assertHost (lib.attrValues hosts)).overrideAttrs {
    buildCommand = ''
      ${pkgs.python3}/bin/python3 ${./opencode-plugins.py} ${generated} \
        ${opencode}/bin/opencode2
      touch "$out"
    '';
  }
