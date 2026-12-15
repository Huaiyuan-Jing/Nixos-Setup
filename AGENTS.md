# AGENTS.md - NixOS Configuration Guide

## Project Overview
NixOS configuration for two machines (Framework laptop + Desktop PC) using flake-based modular structure with automatic Syncthing sync between devices.

**Username:** `hyjing`  
**Window Manager:** niri (KDL config files)  
**Shell:** zsh via Home Manager (Fish-compatible; see `modules/zsh/README.md`)  
**VCS:** jujutsu (`jj`) — commit with `jj commit`, move the bookmark with `jj bookmark move master --to @-`; do not use plain `git commit`.

---

## Directory Structure
```
Nixos-Setup/
├── flake.nix                    # Main flake (framework + desktop hosts)
├── flake.lock                   # Locked dependencies
├── docs/runbooks/onboarding.md  # Onboarding runbook: register a machine as a Host
├── docs/runbooks/security-rotation.md # Credential rotation, runtime probes, repo recreation
├── scripts/onboard-preflight.sh # Non-interactive preflight checks for Onboarding
├── scripts/vpn-up.sh            # School VPN connect: mints the cookie, injects secrets, connects (ADR 0006)
├── scripts/vpn-down.sh          # School VPN disconnect + secrets wipe
├── scripts/easyeffects-measure.py # Measure the loaded EasyEffects output preset's gain per frequency (speakers at 5%)
├── scripts/uiuc-wifi.sh         # Rotate the campus password across the IllinoisNet/eduroam WiFi profiles (security-rotation.md)
├── hosts/                       # Machine-specific configs
│   ├── framework/               # Laptop configuration
│   │   ├── default.nix          # Framework laptop NixOS options
│   │   └── home.nix             # User home-manager config (imports common)
│   └── desktop/                 # Desktop PC configuration
│       ├── default.nix          # Desktop NixOS options
│       ├── home.nix             # User home-manager config (imports common)
│       └── hardware-configuration.nix  # Auto-generated UUIDs/fs
├── modules/                     # Shared configurations
│   ├── system/common.nix        # Core OS settings (locale, users, services)
│   ├── system/apps.nix          # System-wide app installations
│   ├── system/security/exposure.nix # Threat-model surface: firewall allowlist + sysctl baseline, declared once
│   ├── kernel/kernel.nix        # Cached generic cachyos-lto default; desktop selects znver4
│   ├── ssh/ssh.nix              # sshd: pubkey-only, tailnet-only
│   ├── vpn/school.nix           # School VPN: NM openconnect plugin + openconnect (profile is runtime state, ADR 0006)
│   ├── mesh/mesh.json           # Mesh declaration: per-host tailnet IPs + Syncthing ids + external devices + service ports
│   ├── home/common.nix          # Default home-manager user config
│   └── [service]/               # Per-service modules
│       ├── zsh/zsh.nix          # Zsh: Home Manager plugins + Fish-style abbreviations
│       ├── zsh/zshrc.zsh        # Zsh functions (opencode wrappers, update)
│       ├── ghostty/ghostty.nix  # Shared terminal (font/opacity; both hosts)
│       ├── niri/niri.nix        # Window manager (KDL configs)
│       ├── gpg/gpg.nix          # GPG key management
│       ├── helium/helium.nix    # Helium (default browser): package, BROWSER, browser MIME list
│       ├── librewolf/librewolf.nix # LibreWolf (secondary browser): package, UI-scale overrides
│       ├── syncthing/pairing.nix # Pairing: folder set + per-folder device scope + GUI/ports
│       ├── syncthing/ignores.nix # Declarative .stignore rules for Code/Documents/CalibreLib
│       ├── syncthing/README.md   # Ignore rules, deployment order, TrueNAS notes
│       ├── nixvim/nixvim.nix    # Shared default editor; tools inherited from project devShells
│       ├── swayidle/swayidle.nix # Lock/display idle timeouts
│       ├── easyeffects/easyeffects.nix # PipeWire audio effects daemon (both hosts)
│       ├── easyeffects/framework-13-pro.nix # Framework-only speaker presets + per-port autoload
│       ├── docker/docker.nix    # Rootless Docker daemon (no rootful socket/group)
│   ├── opencode/opencode.nix # Native token economy + skills symlinks; single default agent, per-host native auth (ADR 0008)
│   └── ...                  # Other service modules
└── .gitignore                   # Excludes sensitive files (*.password.txt, *private.asc, layout.kdl) and local scratch state (.scratch/)
```

---

## Security Posture

### Threat model
Hardening targets **network attackers** and **secret leakage** only (ADR `docs/adr/0003-threat-model-scope.md`). Physical theft (LUKS + SecureBoot) is already covered; malicious-local-code defenses (trusted-users removal, kernel lockdown) are deliberately out of scope.

### Network exposure
- **Firewall** (`modules/system/security/exposure.nix`): the exposure table declares the explicit allowlist — TCP 22000 + UDP 22000/21027/41641 globally (Syncthing, tailscale); TCP **22 (SSH) and 4096 (OpenCode 2) only on `tailscale0`** on both hosts, plus TCP 8095 (XeStrata API) on desktop's `tailscale0`. No trusted interfaces beyond loopback. The firewall/sysctl config consumes that table, so the table is the only place to edit an exposure decision.
- **sshd**: pubkey-only, root login disabled, tailnet-only (`modules/ssh/ssh.nix`, `openFirewall = false`); authorized keys are read at runtime from `~/.ssh/authorized_keys` (populate it on each host before switching).
- **Desktop LocalLLM**: the pinned native DFlash2 module declares a loopback-only listener on `127.0.0.1:8080`, with no LAN or tailnet firewall opening. For runtime prerequisites, sleep inhibition and verification, read `docs/runbooks/desktop-gpu.md`. Framework does not enable it.
- **Syncthing GUI**: `127.0.0.1:8384` on both hosts; strong password stored in pass (`pass show syncthing/gui-password`). Reach it remotely via SSH port-forward.
- **Steam ports closed** on both hosts. **Sysctl baseline** in `modules/system/security/exposure.nix` (kptr_restrict, dmesg_restrict, SYN cookies, redirect/source-route hardening, strict kernel-level rp_filter on physical interfaces — the nftables check stays "loose" so tailscale keeps working — unprivileged BPF disabled).
- **School VPN** (both hosts): outbound-only OpenConnect client (split tunnel, `vpn.illinois.edu`), so no firewall change was needed. The NM openconnect plugin is fed a per-session cookie minted by `scripts/vpn-up.sh`; NetID + campus password live in pass (`vpn/uiuc`), never in the repo. ADR `docs/adr/0006-school-vpn-access.md`.

### Secrets
- **pass**: one store per machine, encrypted to the shared PGP identity keypair (`~/.password-store`). Interactive secrets (e.g., Syncthing GUI password) live here.
- **GitHub push**: gh's OAuth token in each host's keyring (`gh auth login` + `gh auth setup-git`), never in pass or the repo; the public remote is `https://github.com/Huaiyuan-Jing/Nixos-Setup.git` and fetches are anonymous (ADR `docs/adr/0021-github-https-remote.md`).
- **No secrets in the repo, ever**: the public history already had to be recreated once (ADR `docs/adr/0002-public-repo-recreation.md`). If a system-level secret ever becomes necessary again, re-introduce sops-nix then — it was removed with aerc (the only managed secret) to keep the setup minimal.

### Boot & disk
**Disk encryption (LUKS):** Both devices use LUKS device mapping  
**Boot loader:** lanzaboote with SecureBoot via sbctl (`/var/lib/sbctl`)

---

## Key Features & Configuration

### Multi-Device Setup (Framework ↔ Desktop via Syncthing)
**Synching:** Documents, Code, CalibreLib folders  
**Pairing module:** `modules/syncthing/pairing.nix` owns the shared folder set, per-folder device scope, GUI loopback binding, and user/group/dataDir plumbing. Peers are derived from the mesh declaration: every other registered host is a peer, plus the external devices (`mesh.externalDevices`, e.g. the TrueNAS), so both hosts build the same folder map from that one declaration.
**Folders synced between devices:**
- **Documents**: `/home/hyjing/Documents` (syncthing folder "default" on both)
- **Code**: `/home/hyjing/Code` (folder "ajz7t-ucwpu"; desktop ↔ framework ↔ TrueNAS only, never the phone)
- **CalibreLib**: `/home/hyjing/CalibreLib`  (library "wkcpg-nj4tv")
**External devices:**
- **TrueNAS**: device `truenas` (syncthing id in `modules/mesh/mesh.json`) — shares every folder, including Code
- **Phone**: device `phone` — Documents and CalibreLib only

**Ignore rules** are declarative in `modules/syncthing/ignores.nix`. `pairing.nix` applies them twice: through `services.syncthing.settings.folders.<name>.ignorePatterns` and through the `syncthing-ignores` activation script, which seeds `<folder>/.stignore` before the service starts so the first scan cannot upload build output. Edit that file, never the Syncthing GUI — activation rewrites `.stignore` on every switch. The external TrueNAS needs the Code patterns pasted once (see `modules/syncthing/README.md`).

**Note:** `modules/niri/niri/cfg/layout.kdl` is gitignored because it's synced between devices via syncthing and is machine-specific. Modify on the host you want to take effect.

### New Host Onboarding
Bought a new computer? Install NixOS on it the usual way (LUKS + UEFI, user `hyjing`), then follow `docs/runbooks/onboarding.md`: preflight (`scripts/onboard-preflight.sh`) → clone → hostname → hardware config → tailscale login (captures the tailnet IP) → Syncthing device id → mesh entry in `modules/mesh/mesh.json` → host files. It deliberately stops before build, secrets and SecureBoot: build and boot yourself (`sudo nixos-rebuild boot --flake '.#<host>' && sudo reboot`), then set up per-host secrets per `docs/runbooks/security-rotation.md`. The mesh entry is local-only until you commit/push it; existing hosts pick it up on their next switch. The interactive wizards were deleted in favour of these runbooks (ADR `docs/adr/0015-onboarding-runbook.md`).

### Machine-Specific Configurations
**Framework (laptop/Core Ultra 5 325):**
- UEFI boot with lanzaboote + SecureBoot
- Power management: upower, power-profiles-daemon, powertop
- Integrated graphics
- Internal panel pinned to `2880x1920@120.000` (`mode` in `modules/niri/niri/cfg/display.kdl`), VRR on-demand

**Desktop (PC/Ryzen 7 7800X3D):**
- UEFI boot with lanzaboote + SecureBoot  
- AMD kernel modules (`kvm-amd`) + CPU microcode updates
- **GPU roles**: Intel Arc Pro B70 currently handles desktop/games and local compute; a future OCuLink RX 9060 XT will take over display/games, leaving Intel for compute. Host-specific drivers/runtimes live in `hosts/desktop/default.nix`. For GPU changes, LLM backend selection or the OCuLink display migration, read `docs/runbooks/desktop-gpu.md`.
- **Honkai Star Rail game launcher**: available but disabled by default

### Docker (rootless, both hosts)
`modules/docker/docker.nix` runs Docker **rootless only**: a per-user `dockerd-rootless` systemd service on `$XDG_RUNTIME_DIR/docker.sock`, no `/run/docker.sock`, no docker group. `DOCKER_HOST` is set automatically for login shells; `docker-compose` is installed system-wide.

### Steam (both hosts)
Steam runs with CachyOS's x86-64-v3-compiled Proton (`pkgs.proton-cachyos-bin_x86_64_v3`, cached by chaotic-nyx) as its Steam Play compatibility tool, wired via `programs.steam.extraCompatPackages` in `modules/system/apps.nix`.

### EasyEffects (both hosts)
`modules/easyeffects/easyeffects.nix` enables the home-manager EasyEffects service, so the PipeWire effects daemon (`--service-mode`) starts with the graphical session and the `easyeffects` GUI is on PATH on both hosts. `programs.dconf.enable` is already enabled by the GNOME stack (the daemon's settings backend). The Framework host also imports `modules/easyeffects/framework-13-pro.nix`: declared output presets for the 13 Pro's side-firing speakers (`FW13 Pro Speakers`, from a community-measured EQ curve; `Flat`; and `General Clarity`, fetched pinned from kchimbodza's GPL repo). The `Speakers` route autoloads the speaker preset, `Headphones` autoloads `Flat`, and every other output falls back to `Flat`. The presets are read-only store symlinks, so tune under a new name in the GUI and copy the values back. Verify any change with `scripts/easyeffects-measure.py`, not a calculated curve: the speech band (0.5–3 kHz) should measure about 0 dB or more. The desktop's presets remain runtime state in `~/.local/share/easyeffects`. For sources, route names and the tuning workflow, read `modules/easyeffects/README.md`.

### Default browser (both hosts)
`modules/helium/helium.nix` installs Helium (from the `helium` flake input), sets it as `BROWSER` and owns the browser MIME list (`helium.mimeTypes`); `modules/home/common.nix` consumes that list when it writes the single `mimeapps.list`, making `helium.desktop` the default handler for HTTP/HTTPS, HTML/XHTML and PDF, and the preserved `application/xspf+xml` fallback. An explicit PDF added association compensates for Helium's desktop entry not advertising PDF support (Chromium's built-in viewer opens it). Niri's `Mod+B` launches Helium. LibreWolf stays installed as a secondary browser with its declared UI scale (`modules/librewolf/librewolf.nix`); see `modules/helium/README.md`.

### LibreWolf UI scale (both hosts)
`Ctrl+`/`Ctrl-` in LibreWolf is page zoom and never scales the browser chrome (tab strip, vertical-tabs sidebar, bookmarks, toolbars), so a small UI is fixed with preferences, not a shortcut. `modules/librewolf/librewolf.nix` declares `librewolfUi.devPixelsPerPx = "-1.0"` (follow the compositor: niri's `scale`, `1.25` on desktop), `textScaleFactor = 110`, `osZoomBehavior = 1` and `uidensity = 0` (normal, not compact), and writes them with `pref(...)` — not `defaultPref(...)` — into `~/.config/librewolf/librewolf/librewolf.overrides.cfg`, so a stale `prefs.js` value cannot win; profile, bookmarks and extensions stay runtime state. Linux Firefox has one window device pixel ratio, so `textScaleFactor` is proportional zoom: about:support reports `compositor scale x textScaleFactor / 100` (`1.375` on desktop, not `1.25`), and page content grows with the chrome. For the sizing model, the trade-offs and the `about:support` verification step, read `modules/librewolf/README.md`.

### Archive manager (both hosts)
`modules/home/common.nix` installs File Roller and makes it the explicit default handler for archive MIME types (`zip`, `7z`, `rar`, `tar.*`, `gz`/`bz2`/`xz`/`zst`/`lz4`/`lzip`/`lzma`, `cpio`, `cab`, etc.). This overrides Prism Launcher's `application/zip` claim (it advertises zip for modpack import); Prism keeps only its modpack-specific MIME types and URL schemes.

### Nixvim (all hosts)
`modules/nixvim/nixvim.nix` is the shared default editor. Desktop text/source/config defaults use the curated `modules/nixvim/mime-types.nix` allowlist and an explicit Ghostty + configured Nixvim `nvim.desktop`; browser/document/media types stay outside the allowlist, and File Roller defaults are unchanged. Language tools come from project devShells, entered through Zsh's direnv + nix-direnv integration. When changing editor plugins, language mappings, desktop MIME defaults, project environment integration or deployment, read `modules/nixvim/README.md` for the boundary and exceptions. Home Manager generates the Zsh hook with `programs.direnv.enableZshIntegration`; `modules/zsh/zshrc.zsh` holds the interactive setup. JetBrainsMono Nerd Font is shared and selected by Ghostty.

### Ghostty (both hosts)
`modules/ghostty/ghostty.nix` owns the shared terminal configuration. New windows start at home; tabs and splits retain directory inheritance. For terminal settings, startup directories, Niri integration or deployment, read `modules/ghostty/README.md`; the out-of-store Niri shortcut changes before a system switch installs the new executable.

### Yazi (both hosts)
`modules/yazi/yazi.nix` installs the shared file manager, preview backends, the Starship header plugin, and the pinned smart-filter (`F`), smart-paste (`p`) and system-clipboard (`y`/`x`/`<C-p>`) plugins. The official `y()` directory-following wrapper lives in `modules/zsh/zshrc.zsh`. Read `modules/yazi/README.md` when changing previews, plugins or deployment.

### Zsh (both hosts)
`modules/zsh/zsh.nix` replaces Fish as the login and interactive shell. Home Manager manages completion (case-insensitive for paths/options), autosuggestions (history first, completion fallback), syntax highlighting, the `zsh-completions` plugin, the standalone `sudo` (Esc Esc) and `extract` (`x`) plugins (Oh My Zsh framework disabled; archive backends in `modules/home/common.nix`), `zsh-abbr`, substring history search, Starship, zoxide and the fzf key bindings (Ctrl-R/Ctrl-T/Alt-C); `modules/zsh/zshrc.zsh` keeps the remaining keybindings, `opencode`/`oc` wrappers and the `update` function. Starship owns the prompt (`PROMPT`/`RPROMPT`), and zoxide adds `z`/`zi` while leaving `cd` unchanged; fzf also backs the `zi` picker. Every former Fish abbreviation (`js`, `jl`, `jd`, `jn`, `jsq`, `jg`, `jgp`, `jgf`, `jund`, `bd`, `vpn`, `vpnd`) is declared in `zsh-abbr`, and direnv/nix-direnv hook into Zsh through Home Manager. For the Fish → Zsh mapping, the grey ghost-text caveat and deployment notes, read `modules/zsh/README.md`.

### School VPN (both hosts, split tunnel)
`modules/vpn/school.nix` installs the NM openconnect plugin + openconnect CLI. The connection profile is **runtime state** (created by `vpn-up.sh` on first run, like the Syncthing runtime config) because NM forks edited declarative profiles — see ADR `docs/adr/0006-school-vpn-access.md`. Usage: `scripts/vpn-up.sh [push|sms|code]` (default push) / `scripts/vpn-down.sh`, wired as zsh abbreviations `vpn` / `vpnd`; Duo is interactive every time. The pass entry `vpn/uiuc` (line 1 = NetID, line 2 = campus password) is set up interactively by vpn-up on first run if missing. The auth group constant `OpenConnect1 (Split)` lives in `scripts/vpn-up.sh` — if the school renames it, openconnect prints the valid groups on stderr.

### OpenCode (single default agent, nixpkgs build)
OpenCode runs with native per-host auth/model selection and one default agent (ADR 0008). The only CLI is `opencode`, the **nixpkgs** from-source v2 build (`pkgs.opencode`) installed through Home Manager in `modules/opencode/opencode.nix`; the third-party `llm-agents` flake and its `opencode2` package were removed. Reason: `opencode2` v2.3 embedded its persistent PTY daemon (`@opencode/pty`) as a dynamically linked glibc binary with interpreter `/lib64/ld-linux-x86-64.so.2`, which cannot exec on NixOS; every shell degraded to `process daemon unavailable; spawning shell command instead` (a fresh non-PTY shell per command). The nixpkgs wrapper sets `OPENCODE_DISABLE_AUTOUPDATE`, puts `ripgrep` on `PATH` and supplies the `LD_LIBRARY_PATH` the bundled native modules need; `/api/pty` terminals work out of the box (Bun's native PTY). Since 2.3, agent shell commands run under a persistent process daemon that OpenCode unpacks to `${XDG_CACHE_HOME:-~/.cache}/opencode/bin/opencode-pty/<version>/opencode-pty`, a glibc-only binary with interpreter `/lib64/ld-linux-x86-64.so.2`; it execs only because `programs.nix-ld.enable` is set in `modules/system/apps.nix`. Without nix-ld the server retries the daemon start on every command and then spawns the shell itself (`process daemon unavailable; spawning shell command instead`); the regression returned when nixpkgs moved past 2.2.6. Either way each command is a fresh non-interactive `zsh -c` with no tty. After an OpenCode update, check that a shell command adds no `process daemon unavailable` / `Starting opencode-pty` to the server log. `modules/zsh/zshrc.zsh` binds `opencode` and `oc`, keeping `TERM=xterm-256color` for TUI compatibility. `modules/opencode/opencode.nix` configures recoverable output previews, short workflow instructions, the pinned Superpowers V2 plugin and the skill inputs symlinked under `~/.config/opencode/skills` (`matt`, `uiux`, `archify`). Superpowers loads from its Nix store repository directory and registers its own skills/bootstrap.

Home Manager installs one local `opencode-usage` plugin (`modules/opencode/usage/`) for the sidebar, prompt footer and model-callable `plan_usage` tool (per-plan usage for choosing subagent models). Codex, GO, Command Code and DeepSeek use native OpenCode connections; Claude Code and Vela own their local logins. For usage sources, controls and migration from the old plugin, see `modules/opencode/README.md#usage-panel`. No auth snapshots are needed.

For OpenDesign GO Plus model discovery, missing models or funding checks, read `modules/opencode/README.md#opendesign-go-plus-model-discovery`. The local `modules/opencode/opendesign/` plugin owns the model list; static entries bypass its funding filter.

Two published TUI sidebar plugins load from pinned npm tarballs unpacked into the Nix store: `opencode-user-timeline` 0.2.4 (user-message timeline) and `opencode-sessions-sidebar` 0.2.0 (project sessions); their server parts advertise `tui: true`, so the panels mount without a `cli.json` entry. Model windows stay at OpenCode's upstream ChatGPT OAuth caps (GPT-6.1 Sol 500k input, GPT-6 Astra 272k input); the earlier per-model `limit` override that restored Sol's 1.05M catalog window was removed. Start with plain `opencode`; the existing per-host RTK plugin loads normally. Archify's CLI needs `nodejs` (installed in `modules/home/common.nix`).

When changing OpenCode packages, configuration, skills, auth or token economy, read `modules/opencode/README.md` for the source-of-truth paths, deployment steps and runtime caveats. Tokens stay in OpenCode's native auth state, never in the repo or pass.

### Nix store cleanup (both hosts)
Both hosts use standard Lanzaboote and weekly Nix GC. Change boot retention in `flake.nix` and Nix GC in `modules/system/common.nix`. These are separate: Lanzaboote installs before pruning its ESP files, while Nix GC expires profiles and reclaims unreferenced store paths. For Desktop ESP failures or legacy installer entries, read `docs/runbooks/desktop-reinstall.md` before touching `/boot`.

### Kernel Policy
All hosts default to the unmodified `inputs.chaotic.legacyPackages.x86_64-linux.linuxPackages_cachyos-lto` via `lib.mkDefault` in `modules/kernel/kernel.nix`. Only desktop (Ryzen 7 7800X3D) selects `linuxPackages_cachyos-lto-znver4` in `hosts/desktop/default.nix`; Framework (Core Ultra 5 325) and other hosts use the generic build. Both variants are precompiled: keeping Chaotic's own package set preserves binary-cache identity. `flake.lock` selects the versions. For cache verification and deployment, read `modules/kernel/README.md`. ADR `docs/adr/0018-desktop-cached-znver4-kernel.md` records the host-specific selection.

---

## Build Commands
```bash
# Build and switch to a specific configuration
nixos-rebuild switch --flake '.#hostName'  # e.g., framework or desktop

# Evaluate both hosts without building anything:
nix flake check --no-build

# Update dependencies (lock file)
nix flake update                   # updates all inputs
```

`update` (the zsh function in `modules/zsh/zshrc.zsh`) pulls, rebases, runs `nix flake update`, rebuilds this host, and only then commits and pushes `flake.lock`, so a failed rebuild blocks the push. Every interaction happens in its first seconds: it authorizes sudo once (`sudo -v`, kept alive until it exits), reads pass and checks gh before fetching, then fetches anonymously and pushes over HTTPS through gh's credential helper, never prompting afterwards (ADR `docs/adr/0021-github-https-remote.md`). It authenticates the GitHub API with `pass show nix/github-token` (no-scope classic PAT) when present, because unauthenticated requests share the campus NAT's 60/hour quota; `docs/runbooks/security-rotation.md` covers creating, copying and rotating the token. It evaluates the host you are on, not the other one: after a nixpkgs bump, run `nix flake check --no-build` (or just switch the other host) to confirm it still evaluates. A switch that already happened can be reverted with `sudo nixos-rebuild switch --rollback`.

### Kernel deployment (cached kernels)
```bash
nix flake check --no-build         # evaluates both hosts

# Verify both variants without compiling locally or remotely:
nix build '.#nixosConfigurations.framework.config.boot.kernelPackages.kernel^*' \
  '.#nixosConfigurations.desktop.config.boot.kernelPackages.kernel^*' \
  --no-link --max-jobs 0 --builders ''

# Apply on each target host; reboot to load the new kernel:
sudo nixos-rebuild switch --flake ".#$(hostname)"
sudo reboot
```

## Important Variables & Paths

**Niri:**  
- `~/.config/niri` is a runtime symlink to the repo's `modules/niri/niri/` (out-of-store link, not a store copy — so the gitignored `layout.kdl` is included); the path is the `niriRepoPath` option (defaults to the repo location, overridable per host)
- Window management layout: `modules/niri/niri/cfg/layout.kdl` (gitignored because it's machine-specific and synced via Syncthing)

**Zsh:**  
- `modules/zsh/zsh.nix` owns `~/.zshrc` through Home Manager (`programs.zsh.initContent`); `modules/zsh/zshrc.zsh` is the interactive/functions source
- `~/.config/zsh-abbr/user-abbreviations` is Home Manager-managed; edit `programs.zsh.zsh-abbr.abbreviations` in `modules/zsh/zsh.nix`, not the generated file

**GPG:**  
- Identity keypair: one shared PGP identity (`lucien@posteo.com`), primary key on the Framework laptop, subkeys exported to the desktop over the tailnet (see `docs/runbooks/security-rotation.md`)
- Revocation certificate: `~/.gnupg/openpgp-revocs.d/`

**sops age keys:** removed with sops-nix — re-introduce with sops-nix if a system secret appears  
**pass store:** `~/.password-store` per host  

**Runbooks:** `docs/runbooks/onboarding.md` (register a machine as a Host) and `docs/runbooks/security-rotation.md` (credential rotation, runtime verification probes, GUI password setup, GitHub push credential, GitHub repo recreation).

---

## Limitations & Things to Be Aware Of ⚠️
1. **Syncthing runtime config is per-machine**: Each machine has its own Syncthing config directory (`hyjing/syncthing_config/`) — GUI credentials and runtime folder settings are not shared automatically. The Nix-side pairing (folders, GUI loopback) is declared once in the pairing module; peers derive from the mesh declaration.  
2. **Syncthing GUI is loopback-only**: use `ssh -L 8384:127.0.0.1:8384 <host>` from the other machine
3. **Niri layout is device-specific** (`layout.kdl` gitignored): sync happens but the file doesn't — this is by design since layouts differ between screens
4. **OpenCode model selection is separate from LocalLLM**: OpenCode uses native providers; the Desktop's pinned LocalLLM module does not automatically configure a provider in OpenCode. Ollama and llama-prism remain removed.
5. **Honkai Star Rail launcher** is available in flake output but not enabled by default — opt-in in `home.nix`
6. **Kernel cache identity matters**: use Chaotic's unmodified published variants (desktop: znver4; others: generic). Custom CPU/config overrides lose cache coverage. After lock updates, verify substitution before rebuilding (see `modules/kernel/README.md`).
7. **mDNS/avahi (UDP 5353) is still open**: enabled by an upstream module (GNOME/CUPS stack), deliberately left in place; the allowlist lives in one declared table in `modules/system/security/exposure.nix`, so a newly opened port shows up there when you read it
8. **jj is the VCS**: commit with `jj commit`, then `jj bookmark move master --to @-`; plain git commits desync the working copy
9. **School VPN connection profile is runtime state**: created by `scripts/vpn-up.sh` on first run, not declared via ensureProfiles — NetworkManager forks any edited declarative profile and duplicates it on the next boot (ADR `docs/adr/0006-school-vpn-access.md`). Re-creating it from scratch is just `nmcli connection delete uiuc-vpn` + re-run `vpn-up.sh`.
10. **Campus WiFi profiles are runtime state** (`IllinoisNet` + `eduroam`, the latter named `eduroam-manual` on the desktop): per-Host NetworkManager profiles with their own copy of the campus password, held to `ca-cert` + `domain-suffix-match wireless.illinois.edu`. `scripts/uiuc-wifi.sh` discovers them by SSID to rotate the password from `pass vpn/uiuc` (`docs/runbooks/security-rotation.md`).
11. **Zsh abbreviations are declarative**: `~/.config/zsh-abbr/user-abbreviations` is generated by Home Manager, so `abbr --add` at runtime is not persistent — edit `programs.zsh.zsh-abbr.abbreviations` in `modules/zsh/zsh.nix` and rebuild. The old `~/.config/fish` runtime state is no longer managed by this repo.
12. **Prism Launcher advertises `application/zip`** for modpack import, so an archive with no explicit default can open in the Minecraft launcher. `modules/home/common.nix` maps archive types to File Roller; add new formats to `archiveMimeTypes` there.
13. **LibreWolf's profile is runtime state; only its UI scale is declared**: `~/.config/librewolf/librewolf/<random>.default/` (bookmarks, extensions, `prefs.js`) is per-host and not in the repo, so the module targets the stable `librewolf.overrides.cfg` in the profile root instead. `Ctrl+` never scales the chrome by design; adjust `librewolfUi` and see `modules/librewolf/README.md`.
14. **Syncthing ignore rules are declarative and rewritten on every switch**: `.stignore` content comes from `modules/syncthing/ignores.nix` through `ignorePatterns` plus the `syncthing-ignores` activation seed. GUI edits are lost; add exceptions/whitelists to the repo. Code never syncs to the phone, and the external TrueNAS Code folder needs the same patterns pasted manually (see `modules/syncthing/README.md`).

---

## Conventions & Recommendations
- **New modules go under `modules/[service]/[name].nix`**: Use existing patterns (see `modules/system/common.nix`, `modules/ssh/ssh.nix`)  
- **Home config for individual users goes in `home.nix` files**, then add service imports if needed. The common home config (`modules/home/common.nix`) is the default; override by adding to host-specific home.nix  
- **Machine-specific options go only in that machine's default.nix** (e.g., host-only services or hardware quirks)
- **Synced settings are managed outside of git**: e.g., Syncthing credentials and Niri layout.kdl don't live in this repository  
- **Test flake changes locally before switching configs** with `nix flake check --no-build` (evaluates both hosts, builds nothing)
- **Shell aliases/abbreviations**: add Fish-style command abbreviations to `programs.zsh.zsh-abbr.abbreviations`; add functions and keybindings to `modules/zsh/zshrc.zsh`
- **Secrets**: no secrets in the repo, ever — interactive ones go in `pass`; if a system-level secret is needed, re-introduce sops-nix (see Security Posture)

---

## External Dependencies
The flake pulls from these sources (check `flake.nix` for URLs):
- **Chaotic-CX**: Nixpkgs overlay; imported as `nyx-overlay` + `nyx-cache` only, with an explicit registry entry in `flake.nix`. Do not re-import `nyx-registry`: it also manages `nix.nixPath` and brings back the deprecation warning. Current nixpkgs sets `nix.nixPath` by default, so `isDefined` alone is not a deprecation signal.
- **Lanzaboote**: SecureBoot shim (via nix-community)  
- **Helium Browser**  
- **AAGL GTK Launcher** (An Anime Game Launcher) — anime game launcher with GTK GUI
- **bypy-nix**: BaiduNetdisk client (`Huaiyuan-Jing/bypy-nix`)  

Noctalia comes from **nixpkgs** (no flake input). `opencode` is the **nixpkgs** from-source v2 build (`pkgs.opencode`); the former `numtide/llm-agents.nix` input and its `opencode2` package were removed (PTY daemon could not exec on NixOS). Nixvim uses the official `nix-community/nixvim` input with its own compatible nixpkgs. Helium, the AAGL launchers and bypy remain external because nixpkgs has no equivalent.

---

_This file is auto-maintained. Update when significant structural changes are made._

---

## Agent skills

This repo uses [Superpowers](https://github.com/obra/superpowers). `modules/opencode/opencode.nix` loads the pinned `superpowers` flake input through OpenCode V2's `plugins` array. The plugin registers skills and injects the `using-superpowers` bootstrap. Invoke skills with their bare IDs through the native `skill` tool (for example, `brainstorming`, without the `superpowers:` prefix). When a request matches a skill's description, load it before acting and follow its workflow; an already-injected bootstrap does not need loading again.

[Matt Pocock's skills](https://github.com/mattpocock/skills) are also installed on both hosts at `~/.config/opencode/skills/matt` from the pinned `matt-skills` input. They supplement the existing packs; the workflow mapping and `.scratch/` tracker conventions below remain the defaults.

### Intent → skill mapping

| Intent | Skill |
| ------ | ----- |
| New feature, design or unclear requirements | `brainstorming` |
| Stress-test a plan / "grill me" | `grilling` (Matt) |
| Breaking requirements into tasks | `writing-plans` |
| Implementing an approved plan | `executing-plans` + `test-driven-development` |
| Delegated implementation | `subagent-driven-development` |
| Independent parallel tasks | `dispatching-parallel-agents` |
| Bug, failing build or test, unexpected behaviour | `systematic-debugging` |
| Review before merge / respond to review | `requesting-code-review` / `receiving-code-review` |
| Completion claims | `verification-before-completion` |
| Module/API boundary design | `codebase-design` (Matt) |
| Niri/widget/HTML interface work | `ui-ux-pro-max` |
| Architectural decision / ADR | `domain-modeling` (Matt) |
| Finish a change | `finishing-a-development-branch` (use the repo's `jj` commands) |
| Agent instructions / skills | `writing-for-agents` (Matt) / `writing-skills` |
| Superpowers installation or discovery problems | `diagnosing-superpowers` |

Ground framework/library choices in official docs, and review high-stakes or irreversible changes before applying them. For secrets or exposure changes, use this repo's threat model. Superpowers' Git examples must be adapted to this repo's `jj` workflow; commits use `jj commit`, followed by `jj bookmark move master --to @-`.

### Issue tracker

Issues live as markdown files under `.scratch/<feature-slug>/` (local-markdown tracker; the directory is gitignored, so tickets never enter public history). `brainstorming` and `writing-plans` use this tracker instead of their default `docs/superpowers/` paths: `spec.md` holds the design/plan and `issues/` holds one file per task. See `docs/agents/issue-tracker.md`.

### Triage labels

Triage state is a `Status:` line using the canonical labels (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`, `done`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `CONTEXT.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.
