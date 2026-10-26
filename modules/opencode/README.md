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

`~/.config/opencode/skills` is single-sourced from the pinned flake inputs: `skills/agent-skills` ([`github:addyosmani/agent-skills`](https://github.com/addyosmani/agent-skills), symlinked as the whole repo so skills resolve their shared `references/` and `agents/` material), `skills/matt` ([`github:mattpocock/skills`](https://github.com/mattpocock/skills), also the whole repo), `skills/uiux` (`github:nextlevelbuilder/ui-ux-pro-max-skill`, its `.claude/skills` subtree), and `skills/archify` (`github:tt-a1i/archify`, its `archify/` subdir). Matt's pack was restored alongside Addy's on 2026-10-17 at its previous pin (`5b15a47f`); the existing repo workflow rules remain unchanged. Bump the pinned revs in `flake.nix` and re-lock to update. Archify's CLI runs with `node bin/archify.mjs` (Node.js >= 18, provided by `modules/home/common.nix`); the skill package itself is dependency-free. `node_modules/` and `package*.json` stay per-host (opencode's own build artifacts, gitignored by opencode itself) — do not sync them. `checks/27-opencode-skills.nix` verifies all four source links on both hosts.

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

**Quit and restart OpenCode** with plain `opencode`; configuration loads only at startup. If a prior system switch installed the old pure-mode session variable, log out and back in after switching to clear the inherited value.

```sh
# Public Nix option/type and architecture checks on both hosts:
nix flake check --no-build
# Focused CLI integration check (sandboxed, no auth or model requests):
nix build '.#checks.x86_64-linux.17-opencode-token-economy' --no-link -L
# OpenCode 2: both hosts' package selection and isolated CLI startup:
nix build '.#checks.x86_64-linux.25-opencode2' --no-link -L
# All four skill packs are installed from the pinned sources on both hosts:
nix build '.#checks.x86_64-linux.27-opencode-skills' --no-link -L
# After switching, confirm the installed OpenCode 2 version:
opencode2 --version
# Confirm the GPT-6.1 Sol window is 1050000 / 922000 / 128000:
opencode2 api get /api/model
# Inspect the resolved config sources; projects can override global instructions/limits:
opencode debug config
```

`debug config` lists the resolved configuration sources; in 2.1.x it returns a source list rather than a merged config object. The integration check validates the generated document and exercises the session shell endpoint (exit status and complete output) without model requests or user auth. Tool-preview truncation remains upstream behavior; the check pins its configuration. RTK itself remains per-host runtime state. `checks/16-no-litellm.nix` continues to pin the removed proxy/model-routing architecture.
