# Public seam: every host installs the same pinned OpenCode skill sources.
{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  sources = {
    "opencode/skills/agent-skills" = toString inputs.agent-skills;
    "opencode/skills/matt" = toString inputs.matt-skills;
    "opencode/skills/uiux" = "${inputs.uiux-skills}/.claude/skills";
    "opencode/skills/archify" = "${inputs.archify-skills}/archify";
  };
  assertHost = host: name: let
    files = host.config.home-manager.users.hyjing.xdg.configFile;
  in
    lib.assertMsg (files ? "opencode/skills/matt")
    "${name}: Matt skills must be restored alongside the existing skill packs"
    && lib.all (path:
      lib.assertMsg (builtins.hasAttr path files && toString files.${path}.source == sources.${path})
      "${name}: ${path} must use its pinned flake source")
    (builtins.attrNames sources)
    && lib.assertMsg (builtins.pathExists "${inputs.matt-skills}/skills/engineering/tdd/SKILL.md")
    "${name}: the restored Matt source must contain discoverable skills";
in
  c.mkHostCheck "27-opencode-skills" assertHost (lib.attrValues hosts)
