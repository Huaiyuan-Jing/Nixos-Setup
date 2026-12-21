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

## Usage panel

`/usage-toggle` controls visibility; `/usage-refresh` requests a refresh.
The `plan_usage` tool reads limits on the server host. Readings cache for
60 seconds. The TUI and server can use different local logins. When Claude
shows `Expired`, open `claude` and run `/usage` there to renew its login.
Use `vela login` for OpenDesign.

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
that check. Preflight is advisory, not a spending cap. After `/reload`, let
background discovery finish before checking `/models`. On 401/403 reconnect
the key and check the workspace. Temporary outages can reuse approved IDs
for the same account and workspace for up to 24 hours.

## Subscription routing

Opt in per directory in the **server user's** `~/.config/opencode/routing.json`
(honors `XDG_CONFIG_HOME`). The longest matching absolute root wins. Use
`/reload` after editing it; remove a root to disable. Example:

```json
{ "/home/me/Code/project": "shadow" }
```

`shadow` records recommendations without changing calls. `auto` routes new
`general` and `explore` subagents through the available chat models in
`usage/router.mjs`. Explicit model requests and other agents bypass routing.
Configure the main model in the project's `opencode.jsonc`; the router
penalizes using that provider for children. It does not switch a running
controller. Use `plan_usage` for weekly pace (percentage points/hour),
reservations and recent decisions. Plan limits are estimates, not spending
caps; Codex and app limits can differ, and outside usage affects readings.

Prefix the subagent description with `[scout]`, `[implement]`, `[debug]`,
`[review]`, `[vision]` or `[expert]`. Without a prefix, the router uses the
agent and short description. It checks every reported applicable window,
protects 15 weekly points until the last day and shares P90 reservations
across enabled projects on one host. No eligible model means no automatic
launch. A running child keeps its model. After verification the parent
calls `plan_feedback` with the child `sessionID` and `result` (`accepted`
or `rework`). Rework requests a stronger model on the next follow-up, or a
different top-tier model. Completion alone is not a quality vote.

The private `$XDG_STATE_HOME/opencode/router/usage.sqlite` (default
`~/.local/state/opencode/router/usage.sqlite`) records IDs, timing, token
counts, quota snapshots, decisions and feedback, without prompt or output
text. Opening it prunes records older than 28 days. Active steps trigger
sampling at most once per minute per location. Each window needs at least
three single-model intervals before fitting mixed usage. Rates are per
100k total tokens, pooled across variants; unidentifiable models retain
policy estimates. Five completed samples enable task-size quantiles.
Acceptance updates a Beta prior; only low-risk scouting samples the
posterior after ten ratings. To reset learning, disable routing, reload
all affected locations and remove the dedicated `router` state directory.

Run `node --test modules/opencode/usage/*.test.mjs` from the repository root.
