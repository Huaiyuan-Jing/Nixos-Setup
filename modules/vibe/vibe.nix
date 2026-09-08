# modules/vibe/vibe.nix
# Declarative mistral-vibe skills — single-sourced alongside opencode (ADR 0007).
#
# opencode copies each pinned skill flake input whole into
# ~/.config/opencode/skills (its loader scans recursively). The vibe CLI agent
# (mistral-vibe) instead discovers user skills in a FLAT layout: every
# immediate subdirectory of ~/.vibe/skills must hold a SKILL.md. This module
# flattens the same two pinned inputs into one flat base so both agents expose
# the identical skill set:
#   - matt-skills nests skills under skills/<category>/<name>
#   - uiux-skills ships flat under .claude/skills/<name>
# Every directory (at either depth) that contains a SKILL.md becomes
# ~/.vibe/skills/<name>. checks/17-vibe-skills.nix pins the flat layout and
# opencode/vibe source parity.
{
  inputs,
  pkgs,
  ...
}: let
  # One search root per skill input. Vibe reads each root's immediate
  # subdirectories, so both shapes are pulled up to the same depth.
  skillRoots = [
    "${inputs.matt-skills}/skills"
    "${inputs.uiux-skills}/.claude/skills"
  ];
in {
  home.file.".vibe/skills" = {
    source = pkgs.runCommand "vibe-skills" {} ''
      set -euo pipefail
      mkdir -p "$out"
      link_skill() { # $1 = skill dir; link it under its basename
        local name
        name="$(basename "$1")"
        if [ -e "$out/$name" ]; then
          echo "vibe-skills: duplicate skill name '$name' across skill inputs" >&2
          exit 1
        fi
        ln -s "$1" "$out/$name"
      }
      for root in ${builtins.toString skillRoots}; do
        # SKILL.md sits at depth 2 (uiux: .claude/skills/<name>/SKILL.md) or
        # depth 3 (matt: skills/<category>/<name>/SKILL.md) below the root.
        find "$root" -mindepth 2 -maxdepth 3 -name SKILL.md -print0 |
          while IFS= read -r -d ''' file; do
            link_skill "$(dirname "$file")"
          done
      done
    '';
  };
}
