# OpenCode

OpenCode is installed on both hosts with native model selection and per-host auth. The single-default-agent decision is in [ADR 0008](../../docs/adr/0008-remove-litellm-proxy-single-agent.md).

## Packages

Home Manager installs a single CLI on every host:

- `opencode2`: `inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2`, installed by `opencode.nix`. The `llm-agents` input points to [numtide/llm-agents.nix](https://github.com/numtide/llm-agents.nix) and is pinned by `flake.lock`. It retains upstream's own nixpkgs revision, the combination upstream tests. The package exposes `bin/opencode2`.
- The nixpkgs `opencode` is intentionally **not** installed. Zsh binds the familiar names to the v2 binary in `modules/zsh/zshrc.zsh`:

  ```zsh
  opencode2() {
    env TERM=xterm-256color opencode2 "$@"
  }
  opencode() {
    opencode2 "$@"
  }
  oc() {
    opencode2 "$@"
  }
  ```

  `TERM=xterm-256color` remains a TUI compatibility override, including when launched from Ghostty's native `TERM=xterm-ghostty`; `env` execs the binary directly, so the `opencode2` wrapper does not recurse.

OpenCode's background opacity in Ghostty is 0.95, controlled by the shared
`background-opacity` and `background-opacity-cells` settings in
[`modules/ghostty/ghostty.nix`](../ghostty/ghostty.nix). This includes painted
panel backgrounds without changing OpenCode's theme or CLI preferences; other
terminal emulators need their own opacity settings.

Update OpenCode 2 with `nix flake update llm-agents`, then run the checks below and switch each target host. Start it with `opencode` or `opencode2`; use `opencode2 --help` for its CLI. The config, plugin and token-economy guidance below describes the shared `~/.config/opencode` setup; check 25 covers the package selection, the absence of the nixpkgs `opencode`, the zsh wrappers and isolated CLI startup.

The manually hosted OpenCode 2 server uses TCP 4096 on both hosts. The firewall allows this port only on `tailscale0`, via `modules/system/security/exposure.nix` and the desktop's host-specific exposure list. `checks/03-firewall-sysctl.nix` pins this tailnet-only access. Server startup and listener configuration remain per-host runtime state.

## Config & skills

`opencode.nix` generates `~/.config/opencode/opencode.jsonc` and the short `token-economy.md` instruction file. The schema-only baseline from ADR 0008 was extended on 2026-09-10 with native output previews and workflow instructions. Model, provider, reasoning effort, agent steps, tools and compaction settings remain at their native/runtime defaults, with one exception: `providers.openai.models` restores the catalog 1,050,000-token window (922,000 input + 128,000 output) for GPT-6.1 Sol (standard, fast and ultrafast). OpenCode's built-in `opencode.provider.openai-context-caps` plugin otherwise caps ChatGPT OAuth sign-ins at 500,000 input (628,000 context) for Sol. GPT-6 Astra keeps the upstream 272,000-input cap because its long-context price is 5–10× Sol's.

[Superpowers](https://github.com/obra/superpowers) replaces Addy's pack. The `superpowers` flake input pins v7.0.2 (`22f0b463`); the generated V2 `plugins` array points to its Nix store **repository directory**, which contains `index.js`. This follows the local-install option in the [upstream installation guide](https://github.com/obra/superpowers/blob/v7.0.2/.opencode/INSTALL.md) and [OpenCode V2 plugin loading](https://opencode.ai/v2/docs/plugins). Nix provides an immutable, dependency-free source shared by both hosts, so plugin loading needs no runtime package download. Superpowers requires OpenCode >= 2.0.4 and registers its skills plus the `using-superpowers` bootstrap itself. Home Manager removes the former managed `skills/agent-skills` link on activation; no Superpowers skill symlink or `skills.paths` entry is needed.

The other packs remain pinned flake sources under `~/.config/opencode/skills`: `skills/matt` ([`github:mattpocock/skills`](https://github.com/mattpocock/skills), the whole repo), `skills/uiux` (`github:nextlevelbuilder/ui-ux-pro-max-skill`, its `.claude/skills` subtree), and `skills/archify` (`github:tt-a1i/archify`, its `archify/` subdir). Bump a source's pinned rev in `flake.nix` and run `nix flake lock` to update it, then check and switch both hosts. `opencode plugin update` does not update the Nix-managed local Superpowers source. Archify's CLI runs with `node bin/archify.mjs` (Node.js >= 18, provided by `modules/home/common.nix`); the skill package itself is dependency-free. `node_modules/` and `package*.json` stay per-host — do not sync them. Check 27 verifies the Superpowers registration, removal of Addy's input/link, and the three remaining skill links on both hosts; check 17 exercises actual plugin activation and registration of every bundled Superpowers skill.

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

Check 27 verifies both pinned versions and entry points on disk, then starts an isolated service and requires both plugins active with the TUI feature in `/api/plugin`.

## Usage limits (TUI plugin)

[`@mynameistito/opencode-usage-limits`](https://github.com/mynameistito/opencode-plugins/tree/main/packages/opencode-usage-limits) adds a `Usage Limits` sidebar block and prompt-footer quota hints for Codex, DeepSeek, OpenRouter, Z.AI, Synthetic, MiniMax, Moonshot/Kimi, Novita AI, OpenCode GO, Command Code, Qwen and Alibaba Token Plan.

The package is **TUI-only** (it exports only `./tui`), so it belongs in the runtime `~/.config/opencode/cli.json` rather than the generated `opencode.jsonc` `plugins` array. `cli.json` remains per-host runtime state, so install the package manually on each host, pinned to the exact version:

```sh
opencode2 plugin add @mynameistito/opencode-usage-limits@1.3.9
opencode2 plugin list
```

`plugin add` installs the package and its `effect`/Solid dependencies into OpenCode's package cache and records the pinned entry in `cli.json`. This CLI version installs into the global configuration by default; to change the pin, remove the entry (`opencode2 plugin remove <package>`) and add the new exact version.

The provider configuration is declared in [`modules/opencode/usage-limits.jsonc`](usage-limits.jsonc) for both hosts. The panels show **DeepSeek, OpenCode GO and Command Code**; the other non-CLI adapters stay enabled but are hidden while unauthenticated, and `codex` / `qwen` / `alibaba-token-plan` are off (`codex` reports an auth-read error where no OpenAI login exists, and neither host installs the Qwen/Bailian CLIs). Credentials are discovered per host; no secret belongs in the repo.

OpenCode 2 keeps integrations in its own credential store, which is not always mirrored to `~/.local/share/opencode/auth.json` (the file the plugin reads). `commandcode` and `opencode-go` therefore point at a per-host key file, `~/.config/opencode/usage-limits-auth.json` (mode 600), through `authPath`. Populate it from the stored integrations — this prefers a live OpenCode Console OAuth token for GO, because the older GO API keys can expire (`api_key_expired`, shown as "provider credentials were rejected"):

```sh
umask 077
opencode2 auth export | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const j=JSON.parse(s);const cc=j.find(x=>x.integrationID==="commandcode"&&x.active).value.key;const co=j.find(x=>x.integrationID==="opencode"&&x.active).value;const go=co.access&&co.expires>Date.now()?co.access:j.find(x=>x.integrationID==="opencode-go"&&x.active).value.key;process.stdout.write(JSON.stringify({commandcode:{key:cc},"opencode-go":{key:go}},null,2))})' \
  > ~/.config/opencode/usage-limits-auth.json
```

The file is a snapshot: a Console OAuth access token currently lasts about two weeks, so rerun the command when GO stops refreshing. A long-lived GO API key from OpenCode Console, stored with `opencode2 auth login` and exported the same way, avoids that cadence. Restart OpenCode after changing the file.

Check 27 pins the generated configuration, the enabled provider set and the `authPath` values on both hosts; the key files themselves are runtime state. The `cli.json` entry is runtime state too, so `opencode2 plugin list` is the runtime confirmation.

## Auth & models

Model/provider are opencode-native **runtime state per host**: run `opencode auth login` on each machine (ChatGPT/Codex subscription first). Tokens live in opencode's own auth state on the host — never in the repo and never in pass.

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
# Public Nix option/type and architecture checks on both hosts:
nix flake check --no-build
# Config, Superpowers skill registration and shell API (sandboxed, no auth/model requests):
nix build '.#checks.x86_64-linux.17-opencode-token-economy' --no-link -L
# OpenCode 2: both hosts' package selection and isolated CLI startup:
nix build '.#checks.x86_64-linux.25-opencode2' --no-link -L
# Superpowers plugin and three skill links use pinned sources on both hosts:
nix build '.#checks.x86_64-linux.27-opencode-skills' --no-link -L
# After switching, confirm the installed OpenCode 2 version:
opencode2 --version
# Superpowers should be active (server only); its bundled skills should be
# registered. Both sidebar plugins should be active with the tui feature:
opencode2 api get /api/plugin
opencode2 api get /api/skill
# The usage-limits TUI package is installed in the runtime cli.json:
opencode2 plugin list
# Confirm the GPT-6.1 Sol window is 1050000 / 922000 / 128000:
opencode2 api get /api/model
# Inspect the resolved config sources; projects can override global instructions/limits:
opencode debug config
```

You can also ask OpenCode "Tell me about your superpowers" as suggested upstream. Invoke bundled skills by bare ID, for example `brainstorming` or `systematic-debugging`.

`debug config` lists the resolved configuration sources; in 2.1.x it returns a source list rather than a merged config object. The integration check validates the generated document, waits for asynchronous Superpowers activation, verifies its complete native skill catalog, and exercises the session shell endpoint (exit status and complete output) without model requests or user auth. It captures CLI stdout in a regular file because OpenCode 2.2.5 can truncate large API responses when exiting with stdout connected to a pipe. Tool-preview truncation remains upstream behavior; the check pins its configuration. RTK itself remains per-host runtime state. `checks/16-no-litellm.nix` continues to pin the removed proxy/model-routing architecture.
