# Public seam: every host loads Superpowers and the same pinned skill sources.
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
  assertHost = host: name: let
    files = host.config.home-manager.users.hyjing.xdg.configFile;
    oc = builtins.fromJSON (builtins.unsafeDiscardStringContext files."opencode/opencode.jsonc".text);
  in
    lib.assertMsg (!(inputs ? agent-skills) && !(files ? "opencode/skills/agent-skills"))
    "${name}: Superpowers replaces the Addy input and skill symlink"
    && lib.assertMsg ((oc.plugins or []) == [(toString inputs.superpowers)])
    "${name}: load Superpowers once through the V2 plugins directory entry"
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
    && lib.all (path:
      lib.assertMsg (builtins.hasAttr path files && toString files.${path}.source == sources.${path})
      "${name}: ${path} must use its pinned flake source")
    (builtins.attrNames sources)
    && lib.assertMsg (builtins.pathExists "${inputs.matt-skills}/skills/engineering/tdd/SKILL.md")
    "${name}: the Matt source must contain discoverable skills";
in
  c.mkHostCheck "27-opencode-skills" assertHost (lib.attrValues hosts)
