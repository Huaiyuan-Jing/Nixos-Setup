# AGENTS.md - NixOS Configuration Guide

## Project Overview
NixOS configuration for two machines (ThinkPad laptop + Desktop PC) using flake-based modular structure with automatic Syncthing sync between devices.

**Username:** `hyjing`  
**Window Manager:** niri (KDL config files)  
**VCS:** jujutsu (`jj`) — commit with `jj commit`, move the bookmark with `jj bookmark move master --to @-`; do not use plain `git commit`.

---

## Directory Structure
```
Nixos-Setup/
├── flake.nix                    # Main flake (thinkpad + desktop hosts, auto-registered checks)
├── flake.lock                   # Locked dependencies
├── checks/                      # One assertion file per security area, auto-registered by the flake
├── scripts/security-wizard.sh   # Interactive wizard for human-only security steps
├── scripts/onboard-bootstrap.sh # One-shot entry: curl this on a fresh NixOS install to join a host
├── scripts/onboard-host.sh      # Registers the machine as a host (runs from the checkout)
├── scripts/vpn-up.sh            # School VPN connect: mints the cookie, injects secrets, connects (ADR 0006)
├── scripts/vpn-down.sh          # School VPN disconnect + secrets wipe
├── scripts/llm-router-up.sh     # Renders OpenCode-Go/DeepSeek/Gemini keys from pass into /run/llm-router.env + restarts litellm (ADR 0007)
├── hosts/                       # Machine-specific configs
│   ├── thinkpad/                # Laptop configuration
│   │   ├── default.nix          # ThinkPad NixOS options
│   │   └── home.nix             # User home-manager config (imports common)
│   └── desktop/                 # Desktop PC configuration
│       ├── default.nix          # Desktop NixOS options
│       ├── home.nix             # User home-manager config (imports common)
│       └── hardware-configuration.nix  # Auto-generated UUIDs/fs
├── modules/                     # Shared configurations
│   ├── system/common.nix        # Core OS settings (locale, users, services)
│   ├── system/apps.nix          # System-wide app installations
│   ├── system/security/exposure.nix # Threat-model surface: firewall allowlist + sysctl baseline, declared once
│   ├── kernel/kernel.nix        # Kernel policy: self-built NATIVE cachyos-lto (both hosts)
│   ├── kernel/structured-config.nix # Minimal structured config (MODULES/RUST), see kernel.nix
│   ├── ssh/ssh.nix              # sshd: pubkey-only, tailnet-only
│   ├── vpn/school.nix           # School VPN: NM openconnect plugin + openconnect (profile is runtime state, ADR 0006)
│   ├── mesh/mesh.json           # Mesh declaration: per-host tailnet IPs + Syncthing ids + external devices + service ports
│   ├── home/common.nix          # Default home-manager user config
│   └── [service]/               # Per-service modules
│       ├── fish/fish.nix        # Fish shell settings
│       ├── niri/niri.nix        # Window manager (KDL configs)
│       ├── gpg/gpg.nix          # GPG key management
│       ├── syncthing/pairing.nix # Pairing: folders/GUI/ports behind one peer option
│       ├── helix/helix.nix      # Helix editor config
│       ├── swayidle/swayidle.nix # Lock/display idle timeouts
│       ├── docker/docker.nix    # Rootless Docker daemon (no rootful socket/group)
│       ├── llm-router/llm-router.nix # Per-host LiteLLM proxy: alias chains (every alias: Go→DeepSeek→Gemini), loopback-only (ADR 0007)
│       ├── opencode/opencode.nix # Generates ~/.config/opencode/opencode.jsonc + skills symlinks; agents pin to the proxy aliases
│       ├── codex-desktop/codex-desktop.nix # Codex Desktop: mwmdev wrapper around a user-provided official Electron bundle at ~/Code/codex-app (runtime state) + codex CLI
│       └── ...                  # Other service modules
├── pkgs/piliplus/               # Vendored piliplus (upstream 2.1.3 Linux release bundle; nixpkgs pins 2.1.0)
└── .gitignore                   # Excludes sensitive files (*.password.txt, *private.asc, layout.kdl)
```

---

## Security Posture

### Threat model
Hardening targets **network attackers** and **secret leakage** only (ADR `docs/adr/0003-threat-model-scope.md`). Physical theft (LUKS + SecureBoot) is already covered; malicious-local-code defenses (trusted-users removal, kernel lockdown) are deliberately out of scope.

### Network exposure
- **Firewall** (`modules/system/security/exposure.nix`): the exposure table declares the explicit allowlist — TCP 22000 + UDP 22000/21027/41641 globally (Syncthing, tailscale), ports **22 and 11434 only on `tailscale0`**. No trusted interfaces beyond loopback. The firewall/sysctl config consumes the table; changing it trips `checks/03-firewall-sysctl.nix`, which compares computed config against the declared table plus a pinned allowlist.
- **sshd**: pubkey-only, root login disabled, tailnet-only (`modules/ssh/ssh.nix`, `openFirewall = false`); authorized keys are read at runtime from `~/.ssh/authorized_keys` (populate it on each host before switching).
- **Ollama** (desktop): bound to the desktop's tailnet IP `100.87.13.45:11434` (declared in `modules/mesh/mesh.json`), no `OLLAMA_ORIGINS` override so browser origins stay at ollama's default. ThinkPad has no Ollama (no local Open-WebUI front-end anymore; the ollama CLI reaches the desktop over the tailnet).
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

### Multi-Device Setup (ThinkPad ↔ Desktop via Syncthing)
**Synching:** Documents, Code, CalibreLib folders  
**Pairing module:** `modules/syncthing/pairing.nix` owns the shared folder set, GUI loopback binding, and user/group/dataDir plumbing. Peers are derived from the mesh declaration: every other registered host is a peer, plus the external devices (`mesh.externalDevices`, e.g. the TrueNAS) that share the same folder set. A flake check asserts all hosts' folder maps are identical and each device set matches the mesh.
**Folders synced between devices:**
- **Documents**: `/home/hyjing/Documents` (syncthing folder "default" on both)
- **Code**: `/home/hyjing/Code` (folder "ajz7t-ucwpu")
- **CalibreLib**: `/home/hyjing/CalibreLib`  (library "wkcpg-nj4tv")
**External devices (share all synced folders):**
- **TrueNAS**: device `truenas` (syncthing id in `modules/mesh/mesh.json`)

**Note:** `modules/niri/niri/cfg/layout.kdl` is gitignored because it's synced between devices via syncthing and is machine-specific. Modify on the host you want to take effect.

### New Host Onboarding
Bought a new computer? Install NixOS on it the usual way (LUKS + UEFI, user `hyjing`), then run the one-shot bootstrap on it:

```bash
curl -fsSL https://codeberg.org/HYJING/Nixos-Setup/raw/branch/master/scripts/onboard-bootstrap.sh | bash
```

It generates an SSH key (paste it into Codeberg when asked), clones the repo, then hands off to `scripts/onboard-host.sh`, which registers the machine as a host: hostname → hardware-config → SecureBoot enrollment → tailscale login (captures the tailnet IP) → Syncthing device id → mesh entry in `modules/mesh/mesh.json` → host files → jj commit + push → `nixos-rebuild boot` → reboot. Existing hosts pick up the new mesh entry on their next switch (see the checklist the wizard prints). After the first boot, run `scripts/security-wizard.sh` for secrets (pass, PGP, GUI passwords, key ring). Both scripts are idempotent — re-run after a reboot and they continue from saved state (`~/.local/state/nixos-onboard-*.env`).

### Machine-Specific Configurations
**ThinkPad (laptop):**
- UEFI boot with lanzaboote + SecureBoot, initrd systemd
- Power management: upower, power-profiles-daemon, powertop
- Intel graphics
- No ollama/ROCm (GPU-dependent)

**Desktop (PC/Ryzen 9900X):**
- UEFI boot with lanzaboote + SecureBoot  
- AMD kernel modules (`kvm-amd`) + CPU microcode updates
- **Ollama**: ROCm, tailnet-IP bound (see Security Posture), flash attention on, `q4_0` KV cache type, one parallel slot, 4 CPUs
- **Honkai Star Rail game launcher**: available but disabled by default

### Docker (rootless, both hosts)
`modules/docker/docker.nix` runs Docker **rootless only**: a per-user `dockerd-rootless` systemd service on `$XDG_RUNTIME_DIR/docker.sock`, no `/run/docker.sock`, no docker group. `DOCKER_HOST` is set automatically for login shells; `docker-compose` is installed system-wide. `checks/06-docker.nix` pins the no-rootful-daemon decision.

### Steam (both hosts)
Steam runs with CachyOS's x86-64-v3-compiled Proton (`proton-cachyos_x86_64_v3`, cached by chaotic-nyx) as its Steam Play compatibility tool, wired via `programs.steam.extraCompatPackages` in `modules/system/apps.nix`. `checks/12-steam-proton.nix` pins it.

### School VPN (both hosts, split tunnel)
`modules/vpn/school.nix` installs the NM openconnect plugin + openconnect CLI. The connection profile is **runtime state** (created by `vpn-up.sh` on first run, like the Syncthing runtime config) because NM forks edited declarative profiles — see ADR `docs/adr/0006-school-vpn-access.md`. Usage: `scripts/vpn-up.sh [push|sms|code]` (default push) / `scripts/vpn-down.sh`, wired as fish abbreviations `vpn` / `vpnd`; Duo is interactive every time. The pass entry `vpn/uiuc` (line 1 = NetID, line 2 = campus password) is set up interactively by vpn-up on first run if missing. The auth group constant `OpenConnect1 (Split)` lives in `scripts/vpn-up.sh` — if the school renames it, openconnect prints the valid groups on stderr. `checks/13-school-vpn.nix` pins gateway/plugin/script decisions.

### OpenCode model routing (both hosts, LiteLLM proxy)
`modules/llm-router/llm-router.nix` runs a per-host LiteLLM proxy (loopback `127.0.0.1:8080`) in front of opencode; `modules/opencode/opencode.nix` generates `~/.config/opencode/opencode.jsonc` (the kimchi plugin is removed) whose agents pin to the proxy's alias models `reasoning` / `coding` / `quick`. Each alias is an ordered **deployment chain** of three: `reasoning` = Go DeepSeek V4 Pro → direct DeepSeek V4 Pro → Gemini 2.5 Pro; `coding` = Go Kimi K2.7 Code → direct DeepSeek V4 Flash → Gemini flash; `quick` = Go DeepSeek V4 Flash → direct DeepSeek V4 Flash → Gemini flash. Go (the OpenCode Go plan) serves its models from the single OpenAI-compatible endpoint `https://opencode.ai/zen/go/v1` (model ids `deepseek-v4-pro` / `kimi-k2.7-code` / `deepseek-v4-flash`); Go usage hard-stops at $12/5h, $30/week, $60/month and the direct prepaid DeepSeek account is quota-bounded too, so their deployments carry the quota cooldown fuse while Gemini, the auto-renew backstop, carries none. The proxy absorbs quota exhaustion (429/402/5xx) with ordered fallback + a cooldown fuse so a mid-task quota balance-out never interrupts the run. Provider keys are **runtime state**: `scripts/llm-router-up.sh` renders them from `pass` entries `litellm/opencode-go` / `litellm/deepseek` / `litellm/gemini` into `/run/llm-router.env` and restarts the proxy (re-run after every reboot, like `vpn-up.sh`). The proxy master key is a fixed loopback-only string, not a secret. Glossary in `modules/opencode/CONTEXT.md`; ADR `docs/adr/0007-opencode-model-routing-litellm.md`. `checks/16-opencode-router.nix` pins: loopback-only, both hosts identical, kimchi removed, no secret-shaped literals, plus the per-host chain shape (every alias: Go model -> direct DeepSeek -> Gemini). Free-tier providers (Copilot/Ollama Cloud) are deferred — add them as extra `quick` deployments via the `llmRouter.models` option once their auth/model ids are confirmed.

**Skills sync:** `~/.config/opencode/skills` is single-sourced too — `skills/matt` is the pinned `matt-skills` flake input (`github:mattpocock/skills`, rev pinned in `flake.nix`; bump the rev + re-lock to update), and `skills/uiux` is the pinned `uiux-skills` input (`github:nextlevelbuilder/ui-ux-pro-max-skill`, its `.claude/skills` subtree). `node_modules/` and `package*.json` stay per-host (opencode's own plugin build artifacts, gitignored by `~/.config/opencode/.gitignore`) — do not sync those.

### Codex Desktop (both hosts)
Codex Desktop + the codex CLI are installed via home-manager from `modules/codex-desktop/codex-desktop.nix`, backed by the pinned `github:mwmdev/codex-desktop-nixos` flake input. The codex CLI (`pkgs.codex`, nixpkgs) is installed unconditionally; the Electron wrapper from the upstream flake is attached **only** while a *complete* unpacked official bundle is present at `~/Code/codex-app` (runtime state) — the module probes the required artifacts at eval (electron, `resources/app.asar`, `content/webview/index.html`, bundled `openai-bundled` plugin marketplace), so a half-synced bundle is treated as absent: builds never break while the bundle is missing or mid-sync. An incomplete bundle emits an **evaluation** warning listing the missing files and skips the wrapper (never a broken eval) while the codex CLI stays installed — finish the sync, then rebuild. A complete-but-corrupt bundle still fails the wrapper *build* loudly (upstream `package.nix` installPhase) — deliberate. The bundle is OpenAI-proprietary, never in git — it is Syncthing-synced between hosts since `~/Code` is synced and both hosts are x86_64. Also note that once a complete bundle is present, `nix flake check` copies the whole bundle dir into the store at eval time (checks/09 forces toplevel drvPath), so keep the dir free of junk. `checks/18-codex-desktop.nix` pins the wiring.

### Kernel Policy
Both machines share one kernel module (`modules/kernel/kernel.nix`) that rebuilds `linuxPackages_cachyos-lto` through chaotic-nyx's `cachyOverride` with `_processor_opt = "NATIVE"` (`-march=native`): each host compiles its own kernel locally, tuned for its own CPU (Zen 5 + AVX-512 on desktop, Alder Lake on ThinkPad). ThinLTO, `-O3`, BORE + sched_ext are kept; CPU mitigations untouched; `DEBUG_INFO_BTF` stays on for scx/BPF. See `CONTEXT.md` and `docs/adr/0001-kernel-optimization-policy.md`.

---

## Build Commands
```bash
# Build and switch to a specific configuration
nixos-rebuild switch --flake .#hostName  # e.g., thinkpad or desktop

# Security check seam (evaluates both hosts, no builds):
nix flake check --no-build

# Update dependencies (lock file)
nix flake update                   # updates all inputs
```

### Kernel deployment (self-built NATIVE kernels)```bash
# Fast checks before a multi-hour build (on either machine):
nix eval .#nixosConfigurations.<host>.config.boot.kernelPackages.kernel.passthru.cachyConfig.mArch   # must print "NATIVE"
nix flake check --no-build         # evaluates both hosts + all security checks

# Build + boot (run on the TARGET machine only — march=native is machine-specific):
nixos-rebuild boot --flake .#thinkpad && reboot

# Runtime verify after boot:
xz -dc /proc/config.gz | grep CONFIG_X86_NATIVE_CPU   # must print CONFIG_X86_NATIVE_CPU=y
```

## Important Variables & Paths

**Niri:**  
- `~/.config/niri` is a runtime symlink to the repo's `modules/niri/niri/` (out-of-store link, not a store copy — so the gitignored `layout.kdl` is included); the path is the `niriRepoPath` option (defaults to the repo location, overridable per host)
- Window management layout: `modules/niri/niri/cfg/layout.kdl` (gitignored because it's machine-specific and synced via Syncthing)

**GPG:**  
- Identity keypair: one shared PGP identity (`lucien@posteo.com`), primary key on the ThinkPad, subkeys exported to the desktop over the tailnet (see `scripts/security-wizard.sh`)
- Revocation certificate: `~/.gnupg/openpgp-revocs.d/`

**sops age keys:** removed with sops-nix — re-introduce with sops-nix if a system secret appears  
**pass store:** `~/.password-store` per host  

**Security wizard:** `scripts/security-wizard.sh` — run for credential rotation, runtime verification probes, GUI password setup, and Codeberg repo recreation.

---

## Limitations & Things to Be Aware Of ⚠️
1. **Syncthing runtime config is per-machine**: Each machine has its own Syncthing config directory (`hyjing/syncthing_config/`) — GUI credentials and runtime folder settings are not shared automatically. The Nix-side pairing (folders, GUI loopback) is declared once in the pairing module; peers derive from the mesh declaration.  
2. **Syncthing GUI is loopback-only**: use `ssh -L 8384:127.0.0.1:8384 <host>` from the other machine
3. **Niri layout is device-specific** (`layout.kdl` gitignored): sync happens but the file doesn't — this is by design since layouts differ between screens
4. **Ollama only on desktop**, reachable solely via the tailnet (`100.87.13.45:11434`); the desktop must be up and tailscale connected for the ThinkPad's ollama CLI to reach it
5. **Honkai Star Rail launcher** is available in flake output but not enabled by default — opt-in in `home.nix`
6. **Kernels are self-built (NATIVE)**: uncached, machine-specific binaries — each host must compile its own config, never build the desktop config on the ThinkPad (see Kernel Policy above)
7. **mDNS/avahi (UDP 5353) is still open**: enabled by an upstream module (GNOME/CUPS stack), deliberately left in place; the firewall check pins the current allowlist so any future auto-opened port trips CI
8. **jj is the VCS**: commit with `jj commit`, then `jj bookmark move master --to @-`; plain git commits desync the working copy
9. **School VPN connection profile is runtime state**: created by `scripts/vpn-up.sh` on first run, not declared via ensureProfiles — NetworkManager forks any edited declarative profile and duplicates it on the next boot (ADR `docs/adr/0006-school-vpn-access.md`). Re-creating it from scratch is just `nmcli connection delete uiuc-vpn` + re-run `vpn-up.sh`.

---

## Conventions & Recommendations
- **New modules go under `modules/[service]/[name].nix`**: Use existing patterns (see `modules/system/common.nix`, `modules/ssh/ssh.nix`)  
- **Home config for individual users goes in `home.nix` files**, then add service imports if needed. The common home config (`modules/home/common.nix`) is the default; override by adding to host-specific home.nix  
- **Machine-specific options go only in that machine's default.nix** (e.g., Ollama only on desktop)
- **Synced settings are managed outside of git**: e.g., Syncthing credentials and Niri layout.kdl don't live in this repository  
- **Test flake changes locally before switching configs** with `nix flake check --no-build` — security assertions live in `checks/`, one file per area, auto-registered by `flake.nix` (add a file, no flake edit needed)
- **Secrets**: no secrets in the repo, ever — interactive ones go in `pass`; if a system-level secret is needed, re-introduce sops-nix (see Security Posture)

---

## External Dependencies
The flake pulls from these sources (check `flake.nix` for URLs):
- **Chaotic-CX**: Nixpkgs overlay  
- **Noctalia V5 cachix**  
- **Lanzaboote**: SecureBoot shim (via nix-community)  
- **Helium Browser**  
- **AAGL GTK Launcher** (An Anime Game Launcher) — anime game launcher with GTK GUI
- **llmit**: Personal CLI tool (hosted on Codeberg: `HYJING/llmit`)  
- **bypy-nix**: BaiduNetdisk client (`Huaiyuan-Jing/bypy-nix`)  
- **codex-desktop-nixos**: Nix packaging for a user-provided Codex Desktop Electron bundle (`mwmdev/codex-desktop-nixos`)  

---

_This file is auto-maintained. Update when significant structural changes are made._

---

## Agent skills

### Issue tracker

Issues live as markdown files under `.scratch/<feature-slug>/` in this repo (local-markdown tracker). See `docs/agents/issue-tracker.md`.

### Triage labels

Default canonical labels (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`) used as-is. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `CONTEXT.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.
