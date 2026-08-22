# 11: Repo recreation

**What to build:** The Codeberg remote is deleted and the repository pushed anew from a clean single history, after credential rotation is complete and no secret exists in the repo. The wizard carries the human-only steps.

**Blocked by:** 02 (credential rotation wizard), 10 (AGENTS.md rewrite + layout.kdl untrack)

**Status:** ready-for-agent

- [x] Wizard section: delete Codeberg remote, push fresh history, verify no sensitive file appears in any commit of the new history
- [ ] User confirms the new remote is live
