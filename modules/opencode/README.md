# OpenCode

OpenCode is installed on both hosts with native model selection and per-host auth. The single-default-agent decision is in [ADR 0008](../../docs/adr/0008-remove-litellm-proxy-single-agent.md).

## Config & skills

`opencode.nix` generates `~/.config/opencode/opencode.jsonc` and the short `token-economy.md` instruction file. The schema-only baseline from ADR 0008 was extended on 2026-09-10 with native output previews and workflow instructions. Model, provider, reasoning effort, agent steps, tools and compaction settings remain at their native/runtime defaults.

`~/.config/opencode/skills` is single-sourced from the pinned flake inputs: `skills/matt` (`github:mattpocock/skills`) and `skills/uiux` (`github:nextlevelbuilder/ui-ux-pro-max-skill`, its `.claude/skills` subtree). Bump the pinned revs in `flake.nix` and re-lock to update. `node_modules/` and `package*.json` stay per-host (opencode's own build artifacts, gitignored by opencode itself) — do not sync them.

## Auth & models

Model/provider are opencode-native **runtime state per host**: run `opencode auth login` on each machine (ChatGPT/Codex subscription first). Tokens live in opencode's own auth state on the host — never in the repo and never in pass.

## Token economy without external plugins

- Home Manager exports `OPENCODE_PURE=1`. This skips external plugins, including auto-discovered `plugins/*.ts` such as a previously installed RTK plugin. An absent or empty `plugin` list alone does not do that. Built-in native auth still loads; `OPENCODE_DISABLE_DEFAULT_PLUGINS` is deliberately unset.
- Native tool previews are capped at 1000 lines / 32 KiB (upstream defaults: 2000 lines / 50 KiB). Tools using OpenCode's truncation service save the full output and return its path; search/read that file for omitted diagnostics. Some tools, such as Read/Grep, have their own pagination limits. Saved truncation files are temporary (currently cleaned after seven days), not an archive.
- The shared instructions steer scoped reads, context reuse, concise answers, appropriate checks and explicit RTK CLI use when summaries suffice. Exact source, diffs and structured data stay unfiltered. RTK is already installed via `modules/home/common.nix`; no `rtk init` or command-rewriting hook is needed.
- Skills remain available on demand. Old-tool pruning, earlier compaction, smaller models and reduced reasoning budgets are not used as savings mechanisms.

These settings reduce avoidable context and repetition, not the task's completion criteria. Savings depend on the workload; preview thresholds are not a measured percentage reduction in total tokens. A truncated result may require an additional targeted read. `rtk gain` measures RTK's estimates only, not total OpenCode usage or provider billing.

## Apply and verify

On each target host, switch its configuration from this checkout:

```sh
sudo nixos-rebuild switch --flake .#"$(hostname)"
```

Log out and back in to load the Home Manager session variables, then **quit and restart OpenCode**. For an existing login session, launch `OPENCODE_PURE=1 opencode` after switching. OpenCode loads configuration only at startup.

```sh
# Public Nix option/type and architecture checks on both hosts:
nix flake check --no-build
# Focused CLI integration check (sandboxed, no auth or model requests):
nix build .#checks.x86_64-linux.17-opencode-token-economy --no-link -L
# Inspect the merged config; projects can override global instructions/limits:
opencode --pure debug config
```

`debug config` can still list discovered plugin origins in pure mode; this is discovery metadata, not evidence of execution. The integration check exercises the pinned OpenCode CLI with a sentinel local plugin, both output limits, complete saved output, and a failing command's exit status. `checks/16-no-litellm.nix` continues to pin the removed proxy/model-routing architecture.
