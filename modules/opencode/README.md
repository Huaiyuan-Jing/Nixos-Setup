# OpenCode

Edit `opencode.nix` for shared settings, plugin pins and skill directories.
Use `opencode auth login` and select a model separately on each host. Keep
credentials and CLI preferences local. Home Manager installs `claude-ember.json`
and sets `OPENCODE_CLI_CONFIG_CONTENT` to follow the terminal's light/dark mode on both hosts.
This overrides only the theme in `cli.json` after login. `oc` and `opencode` set `TERM` for
the TUI. If shells log `process daemon unavailable`, check that `nix-ld`
can run the unpacked `opencode-pty` daemon.

## Personal memory

The [memory plugin and local engine](memory/README.md) provide cross-session
recall. After activation run `/reload`. Learning is automatic; use
`/memory` to inspect or change notes in plain language. Pair both
workstations separately to enable encrypted replication over Documents.

## Skills and plugins

Change a pinned skill revision in `flake.nix`, run `nix flake lock` and
verify its directory still contains `SKILL.md` and any helper scripts.
After switching, `/reload` refreshes configuration. The server reads
`OPENCODE_DISABLE_CLAUDE_CODE_SKILLS` at startup: if it still discovers
`.claude/skills`, finish active work and run
`OPENCODE_DISABLE_CLAUDE_CODE_SKILLS=1 opencode service restart`.
Use `.opencode/skills` for project additions.

```sh
opencode api get /api/skill | jq -r '.data[].id' | sort
opencode api get /api/plugin
```

Allow discovery to finish before counting. RTK is a per-host plugin; use
`rtk proxy <command>` for exact output.

## Usage queries

The usage plugin has no panel or model tool. It answers one local RPC so Orca
dispatch checks can read plan windows without handling the keys:

```sh
opencode api POST /api/rpc/opencode-usage/read -d '{"input":{"provider":"commandcode"}}'
```

It accepts `commandcode`, `opencode-go` and `openai`. Keep the RPC ID, method and
window labels stable. OpenDesign quotas come from `vela billing`; use
`vela login` to sign in.

With **Sign in with ChatGPT** active, `Codex plan` uses the other saved OpenAI
OAuth connection only if it is unambiguous, uses Codex browser or device login,
and matches the signed-in email. The ChatGPT login stays active for inference.
These are Codex plan windows; check [ChatGPT Settings → Usage](https://chatgpt.com/settings/usage)
for app-specific limits or when no matching connection is available.
OpenCode owns renewal, including one retry for an early `token_expired`
response via `codex-expiry.patch`. If the Codex login needs reconnecting,
use `/connect` → OpenAI and select the intended active account afterwards.

## OpenDesign GO Plus model discovery

Place just the Go Plus workspace ID from the
[dashboard](https://open-design.ai/cloud/dashboard) in
`~/.config/opencode/opendesign-workspace`. Use the same workspace for Vela
and the OpenDesign API key. If saving a key fails with `Integration not found`,
use `opencode --standalone auth login opendesign --method key`.

Keep the static model map empty. The plugin checks tool support and Vela
preflight for Plus coverage and `coding_plan` funding. Static entries bypass
that check. Preflight is advisory, not a spending cap.

Orca reads the initial OpenCode model list. At startup the plugin restores
approved IDs less than six hours old for the same host, workspace, login and
key, then rechecks coverage in the background. During a temporary outage the
plugin can reuse approvals for up to 24 hours from the last successful check.

If Orca misses OpenDesign after a cold start, run `/reload` in OpenCode and
wait for OpenDesign to appear in `/models` before refreshing Orca's model list.
On 401/403 reconnect the key and check the workspace.

Run `node --test modules/opencode/usage/*.test.mjs` from the repository root.
