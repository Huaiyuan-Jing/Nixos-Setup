# OpenCode (single agent)

What opencode is here: the AI coding agent installed declaratively on both hosts, running as a **single default agent**. There is no routing fabric — the per-host LiteLLM proxy and the custom agent zoo (build/planner/coder/reviewer/explore/... pinned to the `litellm/{reasoning,coding,quick}` aliases) were removed from the active config. History: ADR 0007; the removal decision: ADR 0008. This file is co-located with the config it describes (`modules/opencode/opencode.nix`).

## Config & skills

The generated config (`~/.config/opencode/opencode.jsonc`) declares the schema and the Entangle plugin, with no `provider`, `agent`, `model`, or `small_model`, so opencode's own defaults and native provider resolution apply.

Entangle adds phone control of an existing conversation on every host. Restart OpenCode after activating the Home Manager configuration; OpenCode installs the pinned npm plugin at startup. Plugin dependencies stay local to each host. This declaration does not open firewall ports or pair a phone; network access needs separate configuration. Upstream usage: https://github.com/duality-institute/entangle#readme.

`~/.config/opencode/skills` is single-sourced from the pinned flake inputs: `skills/matt` (`github:mattpocock/skills`) and `skills/uiux` (`github:nextlevelbuilder/ui-ux-pro-max-skill`, its `.claude/skills` subtree). Bump the pinned revs in `flake.nix` and re-lock to update. `node_modules/` and `package*.json` stay per-host (opencode's own build artifacts, gitignored by opencode itself) — do not sync them.

## Auth & models

Model/provider are opencode-native **runtime state per host**: run `opencode auth login` on each machine (ChatGPT/Codex subscription first). Tokens live in opencode's own auth state on the host — never in the repo and never in pass.

## Obsolete vocabulary

The former routing vocabulary — tiers (`reasoning`/`coding`/`quick`), aliases, deployment chains, quota cooldown fuses, backstop providers, subagents/delegation — described the removed LiteLLM proxy architecture and is obsolete; it was deleted together with the proxy (history in `docs/adr/0007`, decision in `docs/adr/0008`).
