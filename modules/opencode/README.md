# OpenCode

OpenCode is installed on both hosts with native model selection and per-host auth. The single-default-agent decision is in [ADR 0008](../../docs/adr/0008-remove-litellm-proxy-single-agent.md).

## Packages

Home Manager installs a single CLI on every host:

- `opencode`: `pkgs.opencode`, the nixpkgs from-source build (v2). nixpkgs'
  wrapper sets `OPENCODE_DISABLE_AUTOUPDATE`, puts `ripgrep` on `PATH` and
  provides the `LD_LIBRARY_PATH` (gcc runtime libs, wayland) the bundled native
  modules need. Update it with `nix flake update` and switch both hosts.
- The third-party `llm-agents` flake and its `opencode2` package are **gone**.
- Since 2.3 OpenCode runs agent shell commands under a persistent process
  daemon, `opencode-pty`. It unpacks the daemon to
  `${XDG_CACHE_HOME:-~/.cache}/opencode/bin/opencode-pty/<version>/opencode-pty`.
  The server's environment picks that directory: a server started inside a
  direnv project uses the project's `.direnv/cache`. The binary is dynamically
  linked against glibc only, with interpreter `/lib64/ld-linux-x86-64.so.2`.
  NixOS cannot exec it without a loader, so `programs.nix-ld.enable` is set in
  `modules/system/apps.nix`. Without the loader, the server retries the start
  for every command, then spawns the shell itself
  (`process daemon unavailable; spawning shell command instead`). Either way,
  each command runs as a fresh, non-interactive `zsh -c` (stdin `/dev/null`, no
  tty, no state carried between calls). The daemon only changes the parent
  process: `opencode-pty daemon` instead of the server. nix-ld's compiled-in
  default `NIX_LD` means an already-running server picks the loader up at the
  next switch, without a restart or re-login.
- Zsh keeps the familiar entry points in `modules/zsh/zshrc.zsh`:

  ```zsh
  opencode() {
    env TERM=xterm-256color opencode "$@"
  }
  oc() {
    opencode "$@"
  }
  ```

  `TERM=xterm-256color` remains a TUI compatibility override, including when
  launched from Ghostty's native `TERM=xterm-ghostty`; `env` execs the binary
  directly, so the `opencode` wrapper does not recurse.

Two properties matter: a terminal created through `/api/pty` owns a fresh
`/dev/pts`, is its own session leader and has a controlling tty; and an agent
shell command adds neither `process daemon unavailable` nor `Starting
opencode-pty` to the server log. To verify by hand:

```sh
# the daemon runs and is the parent of agent shell commands:
pgrep -af 'opencode-pty daemon'
# an unpacked daemon must exec (prints a version, not a NixOS stub error):
"${XDG_CACHE_HOME:-$HOME/.cache}"/opencode/bin/opencode-pty/*/opencode-pty --version
# create a terminal, inspect the child, then delete it:
opencode api post /api/pty -d '{}'
ls -l /proc/<pid>/fd/0              # -> /dev/pts/N
ps -o pid,sid,tty -p <pid>          # sid == pid, a new controlling terminal
opencode api delete /api/pty/<id>
# run a shell command in a session, then confirm the counter did not grow:
grep -c 'process daemon unavailable' ~/.local/share/opencode/log/opencode.log
```

`/api/pty` works even without nix-ld, so it proves nothing about the daemon.
Watch the log markers after an OpenCode update instead: each failed shell left
about three of them (two `Starting opencode-pty` retries, one fallback), and
`~/.local/state/opencode/pty/<id>/service.json` never appeared. If a future
daemon links a library beyond glibc, add it to `programs.nix-ld.libraries`;
check with `/run/current-system/sw/share/nix-ld/lib/ld.so --list <binary>`.

Two follow-ups when switching a host:

- The executable is now `opencode`. Anything that still calls `opencode2` at
  runtime (a per-host systemd unit or alias for the TCP 4096 server) must be
  updated; nothing in this repo references it.
- Check the sidebar after a switch. If a published panel fails to mount,
  check its version pin in `opencode.nix` against the installed CLI.

OpenCode's background opacity in Ghostty is 0.95, controlled by the shared
`background-opacity` and `background-opacity-cells` settings in
[`modules/ghostty/ghostty.nix`](../ghostty/ghostty.nix). This includes painted
panel backgrounds without changing OpenCode's theme or CLI preferences; other
terminal emulators need their own opacity settings.

Update OpenCode with `nix flake update`, then switch each target host. Start it with `opencode` (or `oc`); use `opencode --help` for its CLI. The config, plugin and token-economy guidance below describes the shared `~/.config/opencode` setup.

The manually hosted OpenCode 2 server uses TCP 4096 on both hosts. The firewall allows this port only on `tailscale0`, via `modules/system/security/exposure.nix` and the desktop's host-specific exposure list. Server startup and listener configuration remain per-host runtime state.

## Config & skills

`opencode.nix` generates `~/.config/opencode/opencode.jsonc` and the short `token-economy.md` instruction file. The schema-only baseline from ADR 0008 was extended with native output previews, workflow instructions, and the OpenDesign GO Plus provider. Default model selection and other provider settings remain native. OpenCode's built-in `opencode.provider.openai-context-caps` plugin therefore keeps its upstream ChatGPT OAuth caps (GPT-6.1 Sol: 500,000 input / 628,000 context; GPT-6 Astra: 272,000 input). An earlier per-model `providers.openai.models` override restored Sol's 1,050,000-token catalog window (922,000 input + 128,000 output); it was removed so the CLI matches upstream limits on both hosts.

[Superpowers](https://github.com/obra/superpowers) replaces Addy's pack. The `superpowers` flake input pins v7.0.2 (`22f0b463`); the generated V2 `plugins` array points to its Nix store **repository directory**, which contains `index.js`. This follows the local-install option in the [upstream installation guide](https://github.com/obra/superpowers/blob/v7.0.2/.opencode/INSTALL.md) and [OpenCode V2 plugin loading](https://opencode.ai/v2/docs/plugins). Nix provides an immutable, dependency-free source shared by both hosts, so plugin loading needs no runtime package download. Superpowers requires OpenCode >= 2.0.4 and registers its skills plus the `using-superpowers` bootstrap itself. Home Manager removes the former managed `skills/agent-skills` link on activation; no Superpowers skill symlink or `skills.paths` entry is needed.

The other packs remain pinned flake sources under `~/.config/opencode/skills`: `skills/matt` ([`github:mattpocock/skills`](https://github.com/mattpocock/skills), the whole repo), `skills/uiux` (`github:nextlevelbuilder/ui-ux-pro-max-skill`, its `.claude/skills` subtree), and `skills/archify` (`github:tt-a1i/archify`, its `archify/` subdir). Bump a source's pinned rev in `flake.nix` and run `nix flake lock` to update it, then check and switch both hosts. `opencode plugin update` does not update the Nix-managed local Superpowers source. Archify's CLI runs with `node bin/archify.mjs` (Node.js >= 18, provided by `modules/home/common.nix`); the skill package itself is dependency-free. `node_modules/` and `package*.json` stay per-host — do not sync them. The generated config registers the pinned Superpowers source, keeps Addy's input/link out, and links the three remaining skill packs on both hosts; `opencode api get /api/skill` lists every bundled Superpowers skill once the server is running.

## Sidebar plugins

Two published TUI plugins add panels to the session sidebar on both hosts. They load as local plugin directories unpacked from their pinned npm tarballs, so each host runs the same tested build without a runtime package download:

| Plugin | Version | Sidebar panel | Controls |
| --- | --- | --- | --- |
| [`opencode-user-timeline`](https://github.com/huahai0202/opencode-user-timeline) | 0.2.4 | user-message timeline with click-to-jump | `Alt+U`, `/nodes`, command palette |
| [`opencode-sessions-sidebar`](https://github.com/Mangome/opencode-sessions-sidebar) | 0.2.0 | the project's active sessions, click to switch | header to collapse, `/sessions-count` |

Both packages ship built parts: a server entry (`dist/index.js` or `dist/server.js`) that advertises `tui: true`, and `dist/tui.js` through the package's `./tui` export. That is why they go in the generated `plugins` array next to Superpowers rather than `cli.json`: the TUI loads the TUI parts of the plugins its server loads, and both panels then mount in `sidebar.content`. `opencode plugin add` is deliberately not used — it would rewrite the Home Manager-generated `opencode.jsonc` on the next switch.

`npmPlugin` in `opencode.nix` unpacks each tarball into a store directory. Bump one by editing its `version` and `hash`:

```sh
nix store prefetch-file https://registry.npmjs.org/opencode-user-timeline/-/opencode-user-timeline-<version>.tgz --json
```

Both plugins are unpacked from these pinned tarballs at build time, so the local
copies always match the prefetched versions; `opencode api get /api/plugin` on a
running server lists them as active with the TUI feature.

## Usage panel

Home Manager installs one local [`opencode-usage`](usage/) plugin on both
hosts. On activation it retires the old `@mynameistito/opencode-usage-limits@1.3.9`
pin via `opencode plugin remove` and removes the managed `usage-limits.jsonc`.
If another version remains in `opencode plugin list`, remove that exact package
specifier once. No credential export or manual plugin installation is needed.
The new plugin ignores legacy auth snapshots, including `usage-limits-auth.json`.

The active provider appears first and its first limit or balance appears in the
prompt footer. Click **Usage** or a provider to collapse it; selections persist.
Click **Updated** or run `/usage-refresh` for an immediate refresh. `/usage-toggle`
and the **Usage** commands in the command palette provide keyboard access.
OpenCode's built-in `/usage` stays available. The meters show **percent used**
and local reset times. They follow the active theme, with warning at 70% and
error at 90%. Providers refresh independently every 60 seconds.

| Provider | Source and setup |
| --- | --- |
| Codex | Active OpenAI ChatGPT browser or headless sign-in. OpenCode handles OAuth renewal. The plugin queries ChatGPT's `wham/usage` endpoint; some plans only report a weekly limit. |
| Claude | Reads `${CLAUDE_CONFIG_DIR:-~/.claude}/.credentials.json` on the TUI host for Claude Code's usage API. Run `claude` to renew; only Claude Code refreshes its login. |
| OpenDesign | Run `vela login` on the TUI host. Put the Go Plus [workspace ID](https://open-design.ai/cloud/dashboard) alone in `${XDG_CONFIG_HOME:-$HOME/.config}/opencode/opendesign-workspace`. Changes take effect without a reload. Reports the weekly Coding Plan allowance, excluding wallet and flagship credits. |
| OpenCode GO | OpenCode Console's native rolling, weekly and monthly limits. If Console supplies no GO plan, the plugin checks the dedicated `opencode-go` integration. |
| Command Code | Active `commandcode` key. Account scope comes from `whoami`. The monthly percentage is estimated from spent and remaining credits; it is omitted if the summary is unavailable. |
| DeepSeek | Active `deepseek` key. Shows the balance for each currency separately. |

OpenCode integrations are resolved server-side on each query. The plugin RPC
returns only normalized readings. Missing connections are hidden; `Login required`
indicates rejected or incompatible credentials. `Usage unavailable` indicates a
failed lookup or an unexpected response. Claude and OpenDesign can show `cached`
readings until reset for the same login or workspace. Other failures clear the
reading. To verify the OpenAI connection after switching and run the local tests:

```sh
opencode api post /api/rpc/opencode-usage/read -d '{"input":{"provider":"openai"}}'
node --test modules/opencode/usage/*.test.mjs
```

### Model tool

The server plugin registers `plan_usage` as a direct tool with no arguments.
It reports one line per connected OpenCode provider ID with the percentage
used and reset time for each window, or the remaining pay-as-you-go balance.
Each provider has a 60-second cache and a 15-second timeout; concurrent calls
share pending reads. Unlike the panel, the tool reads Claude and OpenDesign
logins on the **server host**, even without a TUI. If Console limits are
unavailable, GO falls back to the `opencode-go` connection.

## Auth & models

Model/provider are opencode-native **runtime state per host**: run `opencode auth login` on each machine (ChatGPT/Codex subscription first). Tokens live in opencode's own auth state on the host — never in the repo and never in pass.

### OpenDesign GO Plus model discovery

Both hosts install the [OpenCode V2 discovery plugin](opendesign/) via
`opencode.nix`. The provider remains OpenDesign Cloud's Chat Completions
endpoint, with no default model override. The static model map is intentionally
empty: configured entries would bypass runtime filtering.

1. On **each host**, complete the Vela login and workspace setup in the usage
   table above. Use the same workspace as the OpenDesign API key.
2. If needed, connect the workspace key with
   `opencode --standalone auth login opendesign --method key`. This uses the
   same native credential store and avoids the shared service's intermittent
   `Integration not found: opendesign` when saving a key. A configured
   `OPENDESIGN_API_KEY` is supported when no saved login is selected.
3. After switching, use `/reload` and allow background discovery to finish
   before checking `/models`. A fresh standalone CLI process may exit before
   the first refresh. The plugin does not call an inference endpoint.

At startup and every six hours the plugin reads the authenticated
`https://amr-link.open-design.ai/v1/models` inventory. If capability data
is missing, the plugin consults matching OpenCode catalog entries for tool
support, text/image inputs and limits. The explicit Flash 1214 and Eco IDs
can inherit Flash family capabilities. These are hints, not a guarantee of
the gateway's exact context limit. Unknown capabilities stay hidden.

For every candidate, `vela billing preflight` must confirm the same workspace
and model, eligible Plus membership, `modelCovered: true`, and available
`coding_plan` funding. Wallet, unknown and non-tool models are excluded.
For example, `opendesign/deepseek-v4.1-flash-1214` is separate from
`opendesign/deepseek-v4.1-flash` and `opendesign/deepseek-v4.1-flash-eco`.
Preflight is advisory, not a spending cap: actual billing depends on the
workspace and remaining credits at request time.

The plugin checks for local connection/workspace changes every minute.
Temporary inventory outages can reuse approved IDs for at most 24 hours
under `$XDG_CACHE_HOME/opencode/opendesign-models` (default `~/.cache`).
Files are isolated by host, workspace and connection. No keys, raw responses
or billing data are saved. A rejected API key or empty list clears the
inventory; a missing billing confirmation excludes that model. If the provider
is empty check the workspace, `vela login`, and reconnect the OpenDesign key
on HTTP 401/403. Test with `node --test modules/opencode/opendesign/*.test.mjs`.

If migrating from the earlier desktop-only setup, confirm the generated `~/.config/opencode/opencode.jsonc` contains `providers.opendesign` after switching. Then move the old `~/.config/opencode/opencode.json` to a backup **only if it contains nothing but the old OpenDesign definition and schema**; otherwise retain its unrelated settings. Use `/reload` and verify the eligible models are listed.

## Token economy with RTK

- Start with plain `opencode`: Home Manager does not set `OPENCODE_PURE`. The existing per-host `~/.config/opencode/plugins/rtk.ts` is auto-discovered and rewrites supported shell commands through `rtk rewrite`. Keep that local plugin; it is not generated or installed by this module. No duplicate `plugin` config entry is needed.
- Native tool previews are capped at 1000 lines / 32 KiB (upstream defaults: 2000 lines / 50 KiB). Tools using OpenCode's truncation service save the full output and return its path; search/read that file for omitted diagnostics. Some tools, such as Read/Grep, have their own pagination limits. Saved truncation files are temporary (currently cleaned after seven days), not an archive.
- The shared instructions steer scoped reads, context reuse, concise answers and appropriate checks. For exact source, diffs and structured data, use dedicated file tools or `rtk proxy <command>` to bypass automatic filtering. The RTK CLI is installed via `modules/home/common.nix`.
- Skills remain available on demand. Old-tool pruning, earlier compaction, smaller models and reduced reasoning budgets are not used as savings mechanisms.

These settings reduce avoidable context and repetition, not the task's completion criteria. Savings depend on the workload; preview thresholds are not a measured percentage reduction in total tokens. A truncated result may require an additional targeted read. `rtk gain` measures RTK's estimates only, not total OpenCode usage or provider billing.

## Apply and verify

On each target host, switch its configuration from this checkout:

```sh
sudo nixos-rebuild switch --flake ".#$(hostname)"
```

OpenCode V2 watches configuration changes and reloads plugins automatically; use `/reload` to force a reload after switching. If a prior system switch installed the old pure-mode session variable, log out and back in after switching to clear the inherited value.

```sh
# Evaluate both hosts' Nix option/type surface and architecture:
nix flake check --no-build
# After switching, confirm the installed OpenCode 2 version:
opencode --version
# Superpowers should be active (server only); its bundled skills should be
# registered. Both sidebar plugins should be active with the tui feature:
opencode api get /api/plugin
opencode api get /api/skill
# Check that opencode-usage is local and the old usage-limits pin is gone:
opencode plugin list
# The resolved model windows should follow upstream defaults (no Sol override):
opencode api get /api/model
# Inspect the resolved config sources; projects can override global instructions:
opencode debug config
```

You can also ask OpenCode "Tell me about your superpowers" as suggested upstream. Invoke bundled skills by bare ID, for example `brainstorming` or `systematic-debugging`.

`debug config` lists the resolved configuration sources; in 2.1.x it returns a source list rather than a merged config object. When capturing `opencode api` output in a script, redirect to a regular file: OpenCode 2.2.5 can truncate large responses when exiting with stdout connected to a pipe. Tool-preview truncation is upstream behavior that this configuration tunes but cannot remove. RTK itself remains per-host runtime state, and the removed proxy/model-routing architecture stays removed (ADR 0008).
