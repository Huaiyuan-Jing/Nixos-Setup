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
├── flake.nix                    # Main flake (framework + desktop hosts, auto-registered checks)
├── flake.lock                   # Locked dependencies
├── checks/                      # One assertion file per security area, auto-registered by the flake
├── docs/runbooks/onboarding.md  # Onboarding runbook: register a machine as a Host
├── docs/runbooks/security-rotation.md # Credential rotation, runtime probes, repo recreation
├── scripts/onboard-preflight.sh # Non-interactive preflight checks for Onboarding
├── scripts/vpn-up.sh            # School VPN connect: mints the cookie, injects secrets, connects (ADR 0006)
├── scripts/vpn-down.sh          # School VPN disconnect + secrets wipe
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
│       ├── librewolf/librewolf.nix # LibreWolf: package, BROWSER, MIME list, UI-scale overrides
│       ├── syncthing/pairing.nix # Pairing: folders/GUI/ports behind one peer option
│       ├── nixvim/nixvim.nix    # Shared default editor; tools inherited from project devShells
│       ├── swayidle/swayidle.nix # Lock/display idle timeouts
│       ├── easyeffects/easyeffects.nix # PipeWire audio effects daemon (both hosts)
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
- **Firewall** (`modules/system/security/exposure.nix`): the exposure table declares the explicit allowlist — TCP 22000 + UDP 22000/21027/41641 globally (Syncthing, tailscale); TCP **22 (SSH) and 4096 (OpenCode 2) only on `tailscale0`** on both hosts, plus TCP 8095 (XeStrata API) on desktop's `tailscale0`. No trusted interfaces beyond loopback. The firewall/sysctl config consumes the table; changing it trips `checks/03-firewall-sysctl.nix`, which compares computed config against the declared table plus a pinned allowlist.
- **sshd**: pubkey-only, root login disabled, tailnet-only (`modules/ssh/ssh.nix`, `openFirewall = false`); authorized keys are read at runtime from `~/.ssh/authorized_keys` (populate it on each host before switching).
- **No local model serving**: ollama (11434) was removed under ADR `docs/adr/0014-remove-local-ollama.md`; the Ternary-Bonsai/llama-prism server (11435) was removed under ADR `docs/adr/0011-remove-local-model-serving.md`. `checks/05-no-ollama.nix` and `checks/19-no-local-models.nix` pin both removals; neither host runs or exposes a model server.
- **Syncthing GUI**: `127.0.0.1:8384` on both hosts; strong password stored in pass (`pass show syncthing/gui-password`). Reach it remotely via SSH port-forward.
- **Steam ports closed** on both hosts. **Sysctl baseline** in `modules/system/security/exposure.nix` (kptr_restrict, dmesg_restrict, SYN cookies, redirect/source-route hardening, strict kernel-level rp_filter on physical interfaces — the nftables check stays "loose" so tailscale keeps working — unprivileged BPF disabled).
- **School VPN** (both hosts): outbound-only OpenConnect client (split tunnel, `vpn.illinois.edu`), so no firewall change was needed. The NM openconnect plugin is fed a per-session cookie minted by `scripts/vpn-up.sh`; NetID + campus password live in pass (`vpn/uiuc`), never in the repo. ADR `docs/adr/0006-school-vpn-access.md`.

### Secrets
- **pass**: one store per machine, encrypted to the shared PGP identity keypair (`~/.password-store`). Interactive secrets (e.g., Syncthing GUI password) live here.
- **No secrets in the repo, ever**: the public history already had to be recreated once (ADR `docs/adr/0002-public-repo-recreation.md`). If a system-level secret ever becomes necessary again, re-introduce sops-nix then — it was removed with aerc (the only managed secret) to keep the setup minimal.

### Boot & disk
**Disk encryption (LUKS):** Both devices use LUKS device mapping  
**Boot loader:** lanzaboote with SecureBoot via sbctl (`/var/lib/sbctl`)

---

## Key Features & Configuration

### Multi-Device Setup (Framework ↔ Desktop via Syncthing)
**Synching:** Documents, CalibreLib folders  
**Pairing module:** `modules/syncthing/pairing.nix` owns the shared folder set, GUI loopback binding, and user/group/dataDir plumbing. Peers are derived from the mesh declaration: every other registered host is a peer, plus the external devices (`mesh.externalDevices`, e.g. the TrueNAS) that share the same folder set. A flake check asserts all hosts' folder maps are identical and each device set matches the mesh.
**Folders synced between devices:**
- **Documents**: `/home/hyjing/Documents` (syncthing folder "default" on both)
- **CalibreLib**: `/home/hyjing/CalibreLib`  (library "wkcpg-nj4tv")
**External devices (share all synced folders):**
- **TrueNAS**: device `truenas` (syncthing id in `modules/mesh/mesh.json`)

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
- **GPU roles**: Intel Arc Pro B70 currently handles desktop/games and local compute; a future OCuLink RX 9060 XT will take over display/games, leaving Intel for compute. Host-specific drivers/runtimes live in `hosts/desktop/default.nix`, guarded by check 24. For GPU changes, LLM backend selection or the OCuLink display migration, read `docs/runbooks/desktop-gpu.md`.
- **Honkai Star Rail game launcher**: available but disabled by default

### Docker (rootless, both hosts)
`modules/docker/docker.nix` runs Docker **rootless only**: a per-user `dockerd-rootless` systemd service on `$XDG_RUNTIME_DIR/docker.sock`, no `/run/docker.sock`, no docker group. `DOCKER_HOST` is set automatically for login shells; `docker-compose` is installed system-wide. `checks/06-docker.nix` pins the no-rootful-daemon decision.

### Steam (both hosts)
Steam runs with CachyOS's x86-64-v3-compiled Proton (`proton-cachyos_x86_64_v3`, cached by chaotic-nyx) as its Steam Play compatibility tool, wired via `programs.steam.extraCompatPackages` in `modules/system/apps.nix`. `checks/12-steam-proton.nix` pins it.

### Horizon launcher (both hosts)
`modules/horizon/horizon.nix` installs the Horizon launcher (Minecraft: Java Edition 26.3 rewritten in Rust) from the **official** Linux release asset (`launcher@0.2.65`, pinned by version and hash), wrapped in `buildFHSEnv` with a desktop entry and the icons from the `horizon` flake input. Sign-in needs Horizon's Azure client ID, which upstream only compiles into release builds (`docs/microsoft-account.md`), so a source build of `launcher/` cannot sign in and the owner gate then blocks play; `docs/forking.md` forbids derived builds from reusing that ID. `HORIZON_LAUNCHER_NO_SELF_UPDATE=1` keeps the store immutable — update by bumping `version`/`hash` in the module and `expectedVersion` in `checks/39-horizon.nix`. No Mojang files are bundled: at runtime the launcher downloads the game files with your own Minecraft account. `checks/39-horizon.nix` pins both hosts' official version, program, FHS wrapper and user namespaces.

### EasyEffects (both hosts)
`modules/easyeffects/easyeffects.nix` enables the home-manager EasyEffects service, so the PipeWire effects daemon (`--service-mode`) starts with the graphical session and the `easyeffects` GUI is on PATH on both hosts. `programs.dconf.enable` is already enabled by the GNOME stack (the daemon's settings backend). Presets/EQ settings are **runtime state** in `~/.config/easyeffects` (not synced, not in the repo) — launch `easyeffects` to build them per host. `checks/18-easyeffects.nix` pins enablement, the dconf dependency, and the graphical-session wiring.

### Default browser (both hosts)
`modules/librewolf/librewolf.nix` installs LibreWolf, sets it as `BROWSER` and owns the browser MIME list; `modules/home/common.nix` consumes that list when it writes the single `mimeapps.list`, making LibreWolf the default handler for HTTP/HTTPS, HTML/XHTML and PDF. An explicit PDF added association compensates for the package's desktop entry not advertising PDF support. Niri's `Mod+B` launches LibreWolf; Helium and the other browsers remain installed. `checks/26-default-browser.nix` verifies both hosts' package, environment and MIME associations.

### LibreWolf UI scale (both hosts)
`Ctrl+`/`Ctrl-` in LibreWolf is page zoom and never scales the browser chrome (tab strip, vertical-tabs sidebar, bookmarks, toolbars), so a small UI is fixed with preferences, not a shortcut. `modules/librewolf/librewolf.nix` declares `librewolfUi.devPixelsPerPx = "-1.0"` (follow the compositor: niri's `scale`, `1.25` on desktop), `textScaleFactor = 110`, `osZoomBehavior = 1` and `uidensity = 0` (normal, not compact), and writes them with `pref(...)` — not `defaultPref(...)` — into `~/.config/librewolf/librewolf/librewolf.overrides.cfg`, so a stale `prefs.js` value cannot win; profile, bookmarks and extensions stay runtime state. Linux Firefox has one window device pixel ratio, so `textScaleFactor` is proportional zoom: about:support reports `compositor scale x textScaleFactor / 100` (`1.375` on desktop, not `1.25`), and page content grows with the chrome. `checks/40-librewolf-ui-scale.nix` pins the file, the `pref()` form and the declared values on both hosts. For the sizing model, the trade-offs and the `about:support` verification step, read `modules/librewolf/README.md`.

### Archive manager (both hosts)
`modules/home/common.nix` installs File Roller and makes it the explicit default handler for archive MIME types (`zip`, `7z`, `rar`, `tar.*`, `gz`/`bz2`/`xz`/`zst`/`lz4`/`lzip`/`lzma`, `cpio`, `cab`, etc.). This overrides Prism Launcher's `application/zip` claim (it advertises zip for modpack import); Prism keeps only its modpack-specific MIME types and URL schemes. `checks/34-archive-handler.nix` pins the associations and resolves representative formats through `gio`.

### Nixvim (all hosts)
`modules/nixvim/nixvim.nix` is the shared default editor. Desktop text/source/config defaults use the curated `modules/nixvim/mime-types.nix` allowlist and an explicit Ghostty + configured Nixvim `nvim.desktop`; browser/document/media types stay outside the allowlist, and File Roller defaults are unchanged. Language tools come from project devShells, entered through Zsh's direnv + nix-direnv integration. When changing editor plugins, language mappings, desktop MIME defaults, project environment integration or deployment, read `modules/nixvim/README.md` for the boundary, exceptions and checks 22/23/37. Home Manager generates the Zsh hook with `programs.direnv.enableZshIntegration`; `modules/zsh/zshrc.zsh` holds the interactive setup. JetBrainsMono Nerd Font is shared and selected by Ghostty.

### Ghostty (both hosts)
`modules/ghostty/ghostty.nix` owns the shared terminal configuration. New windows start at home; tabs and splits retain directory inheritance. For terminal settings, startup directories, Niri integration or deployment, read `modules/ghostty/README.md` (check 28); the out-of-store Niri shortcut changes before a system switch installs the new executable.

### Yazi (both hosts)
`modules/yazi/yazi.nix` installs the shared file manager, preview backends, the Starship header plugin, the pinned smart-filter (`F`), smart-paste (`p`) and system-clipboard (`y`/`x`/`<C-p>`) plugins, and TrueNAS native-SFTP shortcuts (`g s` / `t s`); the official `y()` directory-following wrapper lives in `modules/zsh/zshrc.zsh`. Read `modules/yazi/README.md` when changing previews, the header prompt, remote access, authentication or deployment (check 33), especially the user-accepted native SFTP host-key verification limitation. Credentials stay in each host's SSH agent, not in generated TOML.

### Zsh (both hosts)
`modules/zsh/zsh.nix` replaces Fish as the login and interactive shell. Home Manager manages completion (case-insensitive for paths/options), autosuggestions (history first, completion fallback), syntax highlighting, the `zsh-completions` plugin, the standalone `sudo` (Esc Esc) and `extract` (`x`) plugins (Oh My Zsh framework disabled; archive backends in `modules/home/common.nix`), `zsh-abbr`, substring history search, Starship, zoxide and the fzf key bindings (Ctrl-R/Ctrl-T/Alt-C); `modules/zsh/zshrc.zsh` keeps the remaining keybindings, `opencode`/`oc` wrappers and the `update` function. Starship owns the prompt (`PROMPT`/`RPROMPT`), and zoxide adds `z`/`zi` while leaving `cd` unchanged; fzf also backs the `zi` picker. Every former Fish abbreviation (`js`, `jl`, `jd`, `jn`, `jsq`, `jg`, `jgp`, `jgf`, `jund`, `bd`, `vpn`, `vpnd`) is declared in `zsh-abbr`, and direnv/nix-direnv hook into Zsh through Home Manager. `checks/29-zsh.nix` pins the shell, plugin stack, abbreviations, functions, substring search and fzf integration, exercises Esc Esc in ZLE, and runs the `extract` plugin against representative archives; check 25 probes the OpenCode wrappers. For the Fish → Zsh mapping, the grey ghost-text caveat and deployment notes, read `modules/zsh/README.md`.

### School VPN (both hosts, split tunnel)
`modules/vpn/school.nix` installs the NM openconnect plugin + openconnect CLI. The connection profile is **runtime state** (created by `vpn-up.sh` on first run, like the Syncthing runtime config) because NM forks edited declarative profiles — see ADR `docs/adr/0006-school-vpn-access.md`. Usage: `scripts/vpn-up.sh [push|sms|code]` (default push) / `scripts/vpn-down.sh`, wired as zsh abbreviations `vpn` / `vpnd`; Duo is interactive every time. The pass entry `vpn/uiuc` (line 1 = NetID, line 2 = campus password) is set up interactively by vpn-up on first run if missing. The auth group constant `OpenConnect1 (Split)` lives in `scripts/vpn-up.sh` — if the school renames it, openconnect prints the valid groups on stderr. `checks/13-school-vpn.nix` pins gateway/plugin/script decisions.

### OpenCode (single default agent, nixpkgs build)
OpenCode runs with native per-host auth/model selection and one default agent (ADR 0008). The only CLI is `opencode`, the **nixpkgs** from-source v2 build (`pkgs.opencode`) installed through Home Manager in `modules/opencode/opencode.nix`; the third-party `llm-agents` flake and its `opencode2` package were removed. Reason: `opencode2` v2.3 embedded its persistent PTY daemon (`@opencode/pty`) as a dynamically linked glibc binary with interpreter `/lib64/ld-linux-x86-64.so.2`, which cannot exec on NixOS; every shell degraded to `process daemon unavailable; spawning shell command instead` (a fresh non-PTY shell per command). The nixpkgs wrapper sets `OPENCODE_DISABLE_AUTOUPDATE`, puts `ripgrep` on `PATH` and supplies the `LD_LIBRARY_PATH` the bundled native modules need; PTY allocation works out of the box (Bun's native PTY), and 2.2.6 never starts the embedded `@opencode/pty` daemon. Check 17 pins both: `/api/pty` must yield a child with a fresh `/dev/pts`, its own session and a controlling tty, and a shell command must leave no `process daemon unavailable` / `Starting opencode-pty` in the server log (the exact fallback the removed build emitted on NixOS). `modules/zsh/zshrc.zsh` binds `opencode` and `oc`, keeping `TERM=xterm-256color` for TUI compatibility. `modules/opencode/opencode.nix` configures recoverable output previews, short workflow instructions, the pinned Superpowers V2 plugin, the skill inputs symlinked under `~/.config/opencode/skills` (`matt`, `uiux`, `archify`), and the shared `usage-limits.jsonc` provider configuration. Superpowers loads from its Nix store repository directory and registers its own skills/bootstrap. The `@mynameistito/opencode-usage-limits` TUI plugin is TUI-only, so each host installs it manually with `opencode plugin add @mynameistito/opencode-usage-limits@<version>` into the runtime `~/.config/opencode/cli.json`; the repo declares only its provider config (no secrets; the panel shows DeepSeek, OpenCode GO and Command Code, with keys in the per-host runtime `~/.config/opencode/usage-limits-auth.json`). Two published TUI sidebar plugins load from pinned npm tarballs unpacked into the Nix store: `opencode-user-timeline` 0.2.4 (user-message timeline) and `opencode-sessions-sidebar` 0.2.0 (project sessions); their server parts advertise `tui: true`, so the panels mount without a `cli.json` entry. The module also restores the catalog 1.05M window (922k input + 128k output) for GPT-6.1 Sol (standard/fast/ultrafast) through per-model `limit` overrides; GPT-6 Astra keeps the upstream ChatGPT OAuth cap. Start with plain `opencode`; the existing per-host RTK plugin loads normally. Archify's CLI needs `nodejs` (installed in `modules/home/common.nix`). Checks 16/17 pin the architecture, token-economy behavior, runtime Superpowers skill registration and PTY allocation; check 25 verifies both hosts' package selection, the zsh wrappers, and isolated CLI startup. Check 27 pins the Superpowers plugin, the two pinned sidebar plugins, three skill links and the shared usage-limits provider configuration on both hosts; check 29 pins the Zsh shell and every preserved abbreviation/function.

When changing OpenCode packages, configuration, skills, auth or token economy, read `modules/opencode/README.md` for the source-of-truth paths, deployment steps and runtime caveats. Tokens stay in OpenCode's native auth state, never in the repo or pass.

### Nix store cleanup (both hosts)
`modules/system/common.nix` enables automatic Nix GC weekly (`nix.gc`, `dates = "weekly"`, `Persistent=true`) with `--delete-older-than 14d`, so generations older than two weeks are dropped and unreferenced store paths are reclaimed. `boot.lanzaboote.configurationLimit = 10` (in `flake.nix`) only caps boot-menu entries, not disk usage. `checks/38-nix-gc.nix` pins enablement, the weekly schedule, the 14-day window and timer persistence on both hosts.

### Kernel Policy
All hosts default to the unmodified `inputs.chaotic.legacyPackages.x86_64-linux.linuxPackages_cachyos-lto` via `lib.mkDefault` in `modules/kernel/kernel.nix`. Only desktop (Ryzen 7 7800X3D) selects `linuxPackages_cachyos-lto-znver4` in `hosts/desktop/default.nix`; Framework (Core Ultra 5 325) and other hosts use the generic build. Both variants are precompiled: keeping Chaotic's own package set preserves binary-cache identity. `flake.lock` selects the versions; check 30 verifies each host's upstream derivation/target, minimum kernel version and cache enablement. For cache verification and deployment, read `modules/kernel/README.md`. ADR `docs/adr/0018-desktop-cached-znver4-kernel.md` records the host-specific selection.

---

## Build Commands
```bash
# Build and switch to a specific configuration
nixos-rebuild switch --flake '.#hostName'  # e.g., framework or desktop

# Security check seam (evaluates both hosts, no builds):
nix flake check --no-build

# Update dependencies (lock file)
nix flake update                   # updates all inputs
```

`update` (the zsh function in `modules/zsh/zshrc.zsh`) starts `nix flake check --no-build` (every host and every assertion) **in the background** after `nix flake update` and rebuilds/switches this host at the same time, so the two expensive evaluations overlap instead of running one after the other. `flake.lock` is committed and pushed only after both the check and the rebuild succeed, so a failing check still blocks the push. A failing check leaves `flake.lock` uncommitted and unpushed; because this host has already switched, roll back with `sudo nixos-rebuild switch --rollback` before fixing the check.

### Kernel deployment (cached kernels)
```bash
nix flake check --no-build         # evaluates both hosts + all security checks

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

**Runbooks:** `docs/runbooks/onboarding.md` (register a machine as a Host) and `docs/runbooks/security-rotation.md` (credential rotation, runtime verification probes, GUI password setup, Codeberg repo recreation).

---

## Limitations & Things to Be Aware Of ⚠️
1. **Syncthing runtime config is per-machine**: Each machine has its own Syncthing config directory (`hyjing/syncthing_config/`) — GUI credentials and runtime folder settings are not shared automatically. The Nix-side pairing (folders, GUI loopback) is declared once in the pairing module; peers derive from the mesh declaration.  
2. **Syncthing GUI is loopback-only**: use `ssh -L 8384:127.0.0.1:8384 <host>` from the other machine
3. **Niri layout is device-specific** (`layout.kdl` gitignored): sync happens but the file doesn't — this is by design since layouts differ between screens
4. **No host serves models locally**: ollama was removed (ADR `docs/adr/0014-remove-local-ollama.md`) after the Bonsai/llama-prism server (ADR `docs/adr/0011-remove-local-model-serving.md`); model access goes through opencode's native providers, and the desktop's GPU is free for other work
5. **Honkai Star Rail launcher** is available in flake output but not enabled by default — opt-in in `home.nix`
6. **Kernel cache identity matters**: use Chaotic's unmodified published variants (desktop: znver4; others: generic). Custom CPU/config overrides lose cache coverage. After lock updates, verify substitution before rebuilding (see `modules/kernel/README.md`).
7. **mDNS/avahi (UDP 5353) is still open**: enabled by an upstream module (GNOME/CUPS stack), deliberately left in place; the firewall check pins the current allowlist so any future auto-opened port trips CI
8. **jj is the VCS**: commit with `jj commit`, then `jj bookmark move master --to @-`; plain git commits desync the working copy
9. **School VPN connection profile is runtime state**: created by `scripts/vpn-up.sh` on first run, not declared via ensureProfiles — NetworkManager forks any edited declarative profile and duplicates it on the next boot (ADR `docs/adr/0006-school-vpn-access.md`). Re-creating it from scratch is just `nmcli connection delete uiuc-vpn` + re-run `vpn-up.sh`.
10. **Campus WiFi profiles are runtime state** (`IllinoisNet` + `eduroam`, the latter named `eduroam-manual` on the desktop): per-Host NetworkManager profiles with their own copy of the campus password, held to `ca-cert` + `domain-suffix-match wireless.illinois.edu`. `scripts/uiuc-wifi.sh` discovers them by SSID to rotate the password from `pass vpn/uiuc` (`docs/runbooks/security-rotation.md`).
11. **Zsh abbreviations are declarative**: `~/.config/zsh-abbr/user-abbreviations` is generated by Home Manager, so `abbr --add` at runtime is not persistent — edit `programs.zsh.zsh-abbr.abbreviations` in `modules/zsh/zsh.nix` and rebuild. The old `~/.config/fish` runtime state is no longer managed by this repo.
12. **Prism Launcher advertises `application/zip`** for modpack import, so an archive with no explicit default can open in the Minecraft launcher. `modules/home/common.nix` maps archive types to File Roller; add new formats to `archiveMimeTypes` and `checks/34-archive-handler.nix` together.
13. **LibreWolf's profile is runtime state; only its UI scale is declared**: `~/.config/librewolf/librewolf/<random>.default/` (bookmarks, extensions, `prefs.js`) is per-host and not in the repo, so the module targets the stable `librewolf.overrides.cfg` in the profile root instead. `Ctrl+` never scales the chrome by design; adjust `librewolfUi` and see `modules/librewolf/README.md`.

---

## Conventions & Recommendations
- **New modules go under `modules/[service]/[name].nix`**: Use existing patterns (see `modules/system/common.nix`, `modules/ssh/ssh.nix`)  
- **Home config for individual users goes in `home.nix` files**, then add service imports if needed. The common home config (`modules/home/common.nix`) is the default; override by adding to host-specific home.nix  
- **Machine-specific options go only in that machine's default.nix** (e.g., host-only services or hardware quirks)
- **Synced settings are managed outside of git**: e.g., Syncthing credentials and Niri layout.kdl don't live in this repository  
- **Test flake changes locally before switching configs** with `nix flake check --no-build` — security assertions live in `checks/`, one file per area, auto-registered by `flake.nix` (add a file, no flake edit needed)
- **Shell aliases/abbreviations**: add Fish-style command abbreviations to `programs.zsh.zsh-abbr.abbreviations`; add functions and keybindings to `modules/zsh/zshrc.zsh`
- **Secrets**: no secrets in the repo, ever — interactive ones go in `pass`; if a system-level secret is needed, re-introduce sops-nix (see Security Posture)

---

## External Dependencies
The flake pulls from these sources (check `flake.nix` for URLs):
- **Chaotic-CX**: Nixpkgs overlay; imported as `nyx-overlay` + `nyx-cache` only, with an explicit registry entry in `flake.nix`. `checks/21-no-deprecated-nix-path.nix` guards against re-importing `nyx-registry` and recurring `nix.nixPath` warnings. Current nixpkgs sets `nix.nixPath` by default, so `isDefined` alone is not a deprecation signal.
- **Lanzaboote**: SecureBoot shim (via nix-community)  
- **Helium Browser**  
- **AAGL GTK Launcher** (An Anime Game Launcher) — anime game launcher with GTK GUI
- **bypy-nix**: BaiduNetdisk client (`Huaiyuan-Jing/bypy-nix`)  
- **Horizon**: the official Linux launcher asset from the `github:horizon-rust/horizon` releases (`launcher@x.y.z`), pinned by version and hash in `modules/horizon/horizon.nix`; the flake input stays for its icons and docs (Microsoft sign-in needs the client ID compiled into official builds).

Noctalia comes from **nixpkgs** (no flake input). `opencode` is the **nixpkgs** from-source v2 build (`pkgs.opencode`); the former `numtide/llm-agents.nix` input and its `opencode2` package were removed (PTY daemon could not exec on NixOS). Nixvim uses the official `nix-community/nixvim` input with its own compatible nixpkgs. Helium, Horizon, the AAGL launchers and bypy remain external because nixpkgs has no equivalent.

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

Ground framework/library choices in official docs, and review high-stakes or irreversible changes before applying them. For secrets or exposure changes, use this repo's threat model and security checks. Superpowers' Git examples must be adapted to this repo's `jj` workflow; commits use `jj commit`, followed by `jj bookmark move master --to @-`.

### Issue tracker

Issues live as markdown files under `.scratch/<feature-slug>/` (local-markdown tracker; the directory is gitignored, so tickets never enter public history). `brainstorming` and `writing-plans` use this tracker instead of their default `docs/superpowers/` paths: `spec.md` holds the design/plan and `issues/` holds one file per task. See `docs/agents/issue-tracker.md`.

### Triage labels

Triage state is a `Status:` line using the canonical labels (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`, `done`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `CONTEXT.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.
