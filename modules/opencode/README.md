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
recall. After activation run `/reload`, then `/memory-browse` to open the
native browser or `/memory-toggle` to expand the session sidebar. Pair both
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

Allow discovery to finish before counting. Sidebar plugins load their
server and TUI exports from the same pinned package. To upgrade, change
the version and hash together in Nix. RTK is a per-host plugin; use
`rtk proxy <command>` for exact output.

## Usage panel

`/usage-toggle` controls visibility; `/usage-refresh` requests a refresh.
The `plan_usage` tool reads limits on the server host. Readings cache for
60 seconds. The TUI and server can use different local logins. Run `claude`
to renew Claude Code's login and `vela login` for OpenDesign.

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
