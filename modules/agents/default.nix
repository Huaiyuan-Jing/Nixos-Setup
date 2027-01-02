# One communication policy for every coding agent, including the sessions Orca starts.
{
  xdg.configFile."opencode/communication.md".source = ./communication.md;
  home.file.".pi/agent/AGENTS.md".source = ./communication.md;
  # A Claude rule, not ~/.claude/CLAUDE.md: OpenCode also reads that file and
  # would load the policy twice.
  home.file.".claude/rules/communication.md".source = ./communication.md;
  home.file.".codex/AGENTS.md".source = ./communication.md;
}
