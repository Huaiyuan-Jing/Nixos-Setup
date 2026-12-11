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
- nixpkgs ships 2.2.6, one minor version behind the removed 2.3.0. The pinned
  TUI plugin versions (`opencode-user-timeline` 0.2.4,
  `opencode-sessions-sidebar` 0.2.0, `@mynameistito/opencode-usage-limits`
  1.3.9) are config-load-checked, not visually mounted; if a panel fails to
  mount after the switch, bump that plugin's pin in `opencode.nix`/`cli.json`.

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

## Usage limits (TUI plugin)

[`@mynameistito/opencode-usage-limits`](https://github.com/mynameistito/opencode-plugins/tree/main/packages/opencode-usage-limits) adds a `Usage Limits` sidebar block and prompt-footer quota hints for Codex, DeepSeek, OpenRouter, Z.AI, Synthetic, MiniMax, Moonshot/Kimi, Novita AI, OpenCode GO, Command Code, Qwen and Alibaba Token Plan.

The package is **TUI-only** (it exports only `./tui`), so it belongs in the runtime `~/.config/opencode/cli.json` rather than the generated `opencode.jsonc` `plugins` array. `cli.json` remains per-host runtime state, so install the package manually on each host, pinned to the exact version:

```sh
opencode plugin add @mynameistito/opencode-usage-limits@1.3.9
opencode plugin list
```

`plugin add` installs the package and its `effect`/Solid dependencies into OpenCode's package cache and records the pinned entry in `cli.json`. This CLI version installs into the global configuration by default; to change the pin, remove the entry (`opencode plugin remove <package>`) and add the new exact version.

The provider configuration is declared in [`modules/opencode/usage-limits.jsonc`](usage-limits.jsonc) for both hosts. **OpenAI/Codex, DeepSeek, OpenCode GO and Command Code** are enabled; the other non-CLI adapters stay enabled but are hidden while unauthenticated. `qwen` and `alibaba-token-plan` are off because neither host installs the Qwen/Bailian CLIs. Credentials are discovered per host; no secret belongs in the repo.

OpenCode 2 keeps integrations in its own credential store, which is not always mirrored to `~/.local/share/opencode/auth.json` (the file the plugin reads). `deepseek`, `commandcode` and `opencode-go` therefore point at a per-host key file, `~/.config/opencode/usage-limits-auth.json` (mode 600), through `authPath`. Populate it from the stored integrations — this prefers a live OpenCode Console OAuth token for GO, because the older GO API keys can expire (`api_key_expired`, shown as "provider credentials were rejected"):

```sh
umask 077
opencode auth export | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const j=JSON.parse(s);const cc=j.find(x=>x.integrationID==="commandcode"&&x.active).value.key;const co=j.find(x=>x.integrationID==="opencode"&&x.active).value;const go=co.access&&co.expires>Date.now()?co.access:j.find(x=>x.integrationID==="opencode-go"&&x.active).value.key;process.stdout.write(JSON.stringify({commandcode:{key:cc},"opencode-go":{key:go}},null,2))})' \
  > ~/.config/opencode/usage-limits-auth.json
```

The command above populates GO and Command Code only. Preserve those entries
when adding `deepseek: { "key": "<active DeepSeek key>" }` from the active
`deepseek` integration; never paste keys into the repository or chat. Re-export
the DeepSeek entry when its key changes: an old legacy `auth.json` key can
return HTTP 401 even while OpenCode's active integration works.

Codex in plugin 1.3.9 requires a ChatGPT browser OAuth access token **and**
`accountId` in the legacy OpenCode auth file, or a Codex-style `tokens` file via
`authPath`. The newer `chatgpt-token-sharing` login is not equivalent: the
observed token lacks a readable ChatGPT account ID and the usage endpoint
rejects it with HTTP 401. Use ChatGPT browser authorization for usage access;
do not switch the active model credential just to repair the panel. If the
browser credential lives only in the native integration store, export it to a
private Codex-style file and set `codex.authPath` locally (or explicitly mirror
the browser OAuth entry to the legacy auth file). OAuth snapshots expire and
must be refreshed; the plugin does not refresh them itself.

The file is a snapshot: a Console OAuth access token currently lasts about two weeks, so rerun the command when GO stops refreshing. A long-lived GO API key from OpenCode Console, stored with `opencode auth login` and exported the same way, avoids that cadence. Restart OpenCode after changing the file.

`codex` reads the ChatGPT plan usage from `https://chatgpt.com/backend-api/wham/usage` (`plan_type` plus the primary/secondary rate-limit windows). Its automatic OpenCode lookup only understands the legacy `~/.local/share/opencode/auth.json`; OpenCode 2 stores OAuth tokens in its SQLite credential store, so use a per-host Codex auth file instead. Generate `~/.codex/auth.json` (mode 600) from the active `chatgpt-browser` credential:

```sh
umask 077
mkdir -p ~/.codex
opencode auth export | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const j=JSON.parse(s);const c=j.find(x=>x.integrationID==="openai"&&x.active&&x.value.methodID==="chatgpt-browser");const v=c.value;process.stdout.write(JSON.stringify({tokens:{access_token:v.access,account_id:v.metadata.accountID}},null,2))})' > ~/.codex/auth.json
```

The adapter also falls back to this file when OpenCode auth is rejected. It is a snapshot too: the ChatGPT access token lasts about ten days, so rerun the command when the Codex panel reports credentials rejected. Restart OpenCode after changing the file.

The generated configuration fixes the enabled provider set and the `authPath` values on both hosts; the key files themselves are runtime state. The `cli.json` entry is runtime state too, so `opencode plugin list` is the runtime confirmation.

## OpenDesign Go Plus usage

The separate `opendesign-usage` sidebar panel uses the workspace's real 7-day
Coding Plan allowance and reset from Vela. It does not change `Usage Limits`,
your default model, or provider authentication. The bar shows the portion
used, as in `Usage Limits`; the text shows what is left. The wallet and
flagship allowance are not shown.

After switching to the configuration, run `vela login` as needed on each
host where you want to track the subscription. This browser sign-in is
separate from the OpenDesign inference API key and from the temporary probe.
Put only the OpenDesign Cloud workspace ID on one line in
`${XDG_CONFIG_HOME:-$HOME/.config}/opencode/opendesign-workspace`.
The panel picks up changes to this file without `/reload`. Keep the file
and the Vela login state local to the host. Select
the workspace with the Go Plus subscription in the [Cloud console](https://open-design.ai/cloud/dashboard).

If the panel reports `Quota unavailable`, check the workspace selection
and `vela auth status`; reauthenticate if necessary. `cached` means a
refresh failed; the previous value is hidden after its reported reset.
Removing or renaming the workspace file stops polling; remove the local
plugin entry from `opencode.nix` and switch to hide the panel completely.

## Claude usage

The local `claude-usage` sidebar panel shows the Claude plan usage that Claude
Code's `/usage` reports: a `5h` row when the API reports one, then one row per
weekly limit (`weekly`, plus model-scoped rows such as `weekly · Fable`).
Limit kinds it does not recognise are left out rather than mislabelled. `usage-limits` 1.3.9 has no Claude adapter, so this panel
lives in [`claude-usage/`](claude-usage/) and is built and enabled on both
hosts by `opencode.nix`; no `cli.json` entry or key file is needed.

It reads Claude Code's own login, `${CLAUDE_CONFIG_DIR:-~/.claude}/.credentials.json`,
**read-only** and calls `GET https://api.anthropic.com/api/oauth/usage` every
60 seconds. It never refreshes the OAuth token: a refresh rotates the refresh
token and could sign Claude Code out. Claude Code (including OpenCode's Claude
Agent provider, which runs it) refreshes the roughly 8-hour access token
whenever it runs. If it has not run for longer, the panel keeps the last
reading marked `cached` until that window resets, then shows `Login expired`;
running `claude` once restores it. A host where Claude Code was never logged in
shows `Login expired`.

The endpoint is undocumented. Any unexpected response shows
`Usage unavailable` rather than wrong numbers; update `claude-usage/usage.mjs`
if Anthropic changes it. Run the tests with:

```sh
node --test modules/opencode/claude-usage/usage.test.mjs
```

## Auth & models

Model/provider are opencode-native **runtime state per host**: run `opencode auth login` on each machine (ChatGPT/Codex subscription first). Tokens live in opencode's own auth state on the host — never in the repo and never in pass.

Both hosts get the OpenDesign GO Plus provider from `opencode.nix`, without changing their default model. After switching, connect the workspace key locally on each host (`opencode auth login opendesign --method key`). Existing OpenDesign credentials are reused. The model IDs are `opendesign/deepseek-v4.1-flash` (Standard) and `opendesign/deepseek-v4.1-flash-eco` (Eco). Both use OpenDesign Cloud's Chat Completions endpoint, not DeepSeek directly.

If migrating from the earlier desktop-only setup, confirm the generated `~/.config/opencode/opencode.jsonc` contains `providers.opendesign` after switching. Then move the old `~/.config/opencode/opencode.json` to a backup **only if it contains nothing but the old OpenDesign definition and schema**; otherwise retain its unrelated settings. Use `/reload` and verify both models are still listed.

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
# The usage-limits TUI package is installed in the runtime cli.json:
opencode plugin list
# The resolved model windows should follow upstream defaults (no Sol override):
opencode api get /api/model
# Inspect the resolved config sources; projects can override global instructions:
opencode debug config
```

You can also ask OpenCode "Tell me about your superpowers" as suggested upstream. Invoke bundled skills by bare ID, for example `brainstorming` or `systematic-debugging`.

`debug config` lists the resolved configuration sources; in 2.1.x it returns a source list rather than a merged config object. When capturing `opencode api` output in a script, redirect to a regular file: OpenCode 2.2.5 can truncate large responses when exiting with stdout connected to a pipe. Tool-preview truncation is upstream behavior that this configuration tunes but cannot remove. RTK itself remains per-host runtime state, and the removed proxy/model-routing architecture stays removed (ADR 0008).
