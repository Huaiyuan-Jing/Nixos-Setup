# AGENTS.md - NixOS Configuration Guide

## Project Overview
NixOS configuration for two machines (Framework laptop + Desktop PC) using flake-based modular structure with automatic Syncthing sync between devices.

**Username:** `hyjing`  
**Window Manager:** niri (KDL config files)  
**VCS:** jujutsu (`jj`) — commit with `jj commit`, move the bookmark with `jj bookmark move master --to @-`; do not use plain `git commit`.

---

## Directory Structure
```
Nixos-Setup/
├── flake.nix                    # Main flake (framework + desktop hosts, auto-registered checks)
├── flake.lock                   # Locked dependencies
├── checks/                      # One assertion file per security area, auto-registered by the flake
├── scripts/security-wizard.sh   # Interactive wizard for human-only security steps
├── scripts/onboard-bootstrap.sh # One-shot entry: curl this on a fresh NixOS install to join a host
├── scripts/onboard-host.sh      # Registers the machine as a host (runs from the checkout)
├── scripts/vpn-up.sh            # School VPN connect: mints the cookie, injects secrets, connects (ADR 0006)
├── scripts/vpn-down.sh          # School VPN disconnect + secrets wipe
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
│   ├── kernel/kernel.nix        # Kernel policy: self-built NATIVE cachyos-lto (both hosts)
│   ├── kernel/structured-config.nix # Minimal structured config (MODULES/RUST), see kernel.nix
│   ├── ssh/ssh.nix              # sshd: pubkey-only, tailnet-only
│   ├── ollama/ollama.nix        # Desktop-only local Ollama endpoint, tailnet-only, GPU-resident (ADR 0012/0013)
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
│       ├── easyeffects/easyeffects.nix # PipeWire audio effects daemon (both hosts)
│       ├── docker/docker.nix    # Rootless Docker daemon (no rootful socket/group)
│   ├── opencode/opencode.nix # Native token economy + skills symlinks; single default agent, per-host native auth (ADR 0008)
│   └── ...                  # Other service modules
├── pkgs/helix-flex-grammar.nix  # Flex grammar for Helix (flake output)
├── pkgs/piliplus/               # Vendored piliplus (upstream 2.1.3 Linux release bundle; nixpkgs pins 2.1.0)
└── .gitignore                   # Excludes sensitive files (*.password.txt, *private.asc, layout.kdl)
```

---

## Security Posture

### Threat model
Hardening targets **network attackers** and **secret leakage** only (ADR `docs/adr/0003-threat-model-scope.md`). Physical theft (LUKS + SecureBoot) is already covered; malicious-local-code defenses (trusted-users removal, kernel lockdown) are deliberately out of scope.

### Network exposure
- **Firewall** (`modules/system/security/exposure.nix`): the exposure table declares the explicit allowlist — TCP 22000 + UDP 22000/21027/41641 globally (Syncthing, tailscale), port **22 only on `tailscale0`**, plus the desktop's Ollama **11434 only on `tailscale0`**. No trusted interfaces beyond loopback. The firewall/sysctl config consumes the table; changing it trips `checks/03-firewall-sysctl.nix`, which compares computed config against the declared table plus a pinned allowlist.
- **sshd**: pubkey-only, root login disabled, tailnet-only (`modules/ssh/ssh.nix`, `openFirewall = false`); authorized keys are read at runtime from `~/.ssh/authorized_keys` (populate it on each host before switching).
- **Local model serving (desktop only)**: Ollama binds `0.0.0.0:11434` so loopback and other tailnet hosts both reach it, but the exposure table opens 11434 on `tailscale0` only (`openFirewall = false`; 11434 stays out of the global allowlist and off the Framework laptop). Models are runtime state, never configuration — import one once, by hand (ADR `docs/adr/0012-local-ollama-desktop.md`, tailnet exposure in ADR `docs/adr/0013-tailnet-ollama-desktop.md`). `checks/05-desktop-ollama.nix` pins the bind, the ROCm package, the tuned environment (flash attention, f16 KV, 64K context, one request at a time, no cloud), the tailnet-only exposure and the absence of any model-provisioning unit; the Framework laptop never runs it. The old llama-prism removal stays pinned by `checks/19-no-local-models.nix`.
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

It clones the public repo over HTTPS (no SSH key needed), then hands off to `scripts/onboard-host.sh`, which wires up the local host: hostname → hardware-config → tailscale login (captures the tailnet IP) → Syncthing device id → mesh entry in `modules/mesh/mesh.json` → host files. It deliberately stops there: no SecureBoot enrollment, no commit/push, no build/boot. When ready, build and boot yourself (`sudo nixos-rebuild boot --flake .#<host> && sudo reboot`), then run `scripts/security-wizard.sh` for secrets (pass, PGP, GUI passwords, key ring). The mesh entry is local-only until you commit/push it; existing hosts pick it up on their next switch. Both scripts are idempotent — re-run and they continue from saved state (`~/.local/state/nixos-onboard-*.env`).

### Machine-Specific Configurations
**Framework (laptop):**
- UEFI boot with lanzaboote + SecureBoot
- Power management: upower, power-profiles-daemon, powertop
- Integrated graphics

**Desktop (PC/Ryzen 9900X):**
- UEFI boot with lanzaboote + SecureBoot  
- AMD kernel modules (`kvm-amd`) + CPU microcode updates
- Local Ollama endpoint: RX 9060 XT (gfx1200), tailnet-only (loopback + tailnet), ADR 0012/0013
- **Honkai Star Rail game launcher**: available but disabled by default

### Local Ollama (desktop only)
`modules/ollama/ollama.nix` runs `ollama-rocm` on the RX 9060 XT, bound to `0.0.0.0:11434` so the desktop reaches it on loopback and other tailnet hosts reach it at `http://desktop:11434` (11434 is opened on `tailscale0` only; `openFirewall = false`). Flash attention + f16 KV + `OLLAMA_CONTEXT_LENGTH=65536` keeps a model 100% GPU-resident at ~15.3 GiB VRAM; measured decode is 61/57/53/46 tok/s at 0/12K/32K/64K filled context (ADR `docs/adr/0012-local-ollama-desktop.md`, tailnet exposure in `docs/adr/0013-tailnet-ollama-desktop.md`). **Models are runtime state, not configuration** — the config declares no model. Import one once (with the service up):
```bash
curl -L -o /tmp/model.gguf 'https://huggingface.co/nerkyor/Qwen3.6-35B-A3B-DSV4Pro-SFT-GPT56Sol-RL-Agent-GGUF/resolve/main/Qwen3.6-35B-A3B-DSV4Pro-SFT-GPT56Sol-RL-Agent-LynnStyle-Q3_16G-LynnStyle-imatrix.gguf'
printf 'FROM /tmp/model.gguf\n' > /tmp/Modelfile
ollama create qwen3.6-35b-a3b-q3 -f /tmp/Modelfile
rm /tmp/model.gguf /tmp/Modelfile
```
The imported model carries no `num_ctx`, so the server's 65,536 context applies. Run `ollama run qwen3.6-35b-a3b-q3`; it loads on demand and unloads five minutes after the last request (`ollama stop` frees ~15 GiB immediately). Remote use from the Framework laptop: `OLLAMA_HOST=http://desktop:11434 ollama run qwen3.6-35b-a3b-q3` (or the tailnet IP); `ssh -L 11434:127.0.0.1:11434 desktop` still works. Nothing downloads during `nixos-rebuild`.

### Docker (rootless, both hosts)
`modules/docker/docker.nix` runs Docker **rootless only**: a per-user `dockerd-rootless` systemd service on `$XDG_RUNTIME_DIR/docker.sock`, no `/run/docker.sock`, no docker group. `DOCKER_HOST` is set automatically for login shells; `docker-compose` is installed system-wide. `checks/06-docker.nix` pins the no-rootful-daemon decision.

### Steam (both hosts)
Steam runs with CachyOS's x86-64-v3-compiled Proton (`proton-cachyos_x86_64_v3`, cached by chaotic-nyx) as its Steam Play compatibility tool, wired via `programs.steam.extraCompatPackages` in `modules/system/apps.nix`. `checks/12-steam-proton.nix` pins it.

### EasyEffects (both hosts)
`modules/easyeffects/easyeffects.nix` enables the home-manager EasyEffects service, so the PipeWire effects daemon (`--service-mode`) starts with the graphical session and the `easyeffects` GUI is on PATH on both hosts. `programs.dconf.enable` is already enabled by the GNOME stack (the daemon's settings backend). Presets/EQ settings are **runtime state** in `~/.config/easyeffects` (not synced, not in the repo) — launch `easyeffects` to build them per host. `checks/18-easyeffects.nix` pins enablement, the dconf dependency, and the graphical-session wiring.

### Display refresh (Framework)
`scripts/display-refresh.sh [60|120|toggle]` switches the internal panel through niri IPC (keybind `Mod+Shift+R`, fish abbreviations `d60`/`d120`). 60Hz cuts idle/media playback power; VRR stays `variable-refresh-rate on-demand=true` in `modules/niri/niri/cfg/display.kdl` so panel self-refresh (PSR) survives at idle. The switch is runtime-only — a niri config reload or restart restores 120Hz.

### School VPN (both hosts, split tunnel)
`modules/vpn/school.nix` installs the NM openconnect plugin + openconnect CLI. The connection profile is **runtime state** (created by `vpn-up.sh` on first run, like the Syncthing runtime config) because NM forks edited declarative profiles — see ADR `docs/adr/0006-school-vpn-access.md`. Usage: `scripts/vpn-up.sh [push|sms|code]` (default push) / `scripts/vpn-down.sh`, wired as fish abbreviations `vpn` / `vpnd`; Duo is interactive every time. The pass entry `vpn/uiuc` (line 1 = NetID, line 2 = campus password) is set up interactively by vpn-up on first run if missing. The auth group constant `OpenConnect1 (Split)` lives in `scripts/vpn-up.sh` — if the school renames it, openconnect prints the valid groups on stderr. `checks/13-school-vpn.nix` pins gateway/plugin/script decisions.

### OpenCode (single default agent)
OpenCode runs with native per-host auth/model selection and one default agent (ADR 0008). `modules/opencode/opencode.nix` configures recoverable output previews, short workflow instructions, and the pinned skill inputs symlinked under `~/.config/opencode/skills` (`matt`, `uiux`, `archify`). Start with plain `opencode`; the existing per-host RTK plugin loads normally. Archify's CLI needs `nodejs` (installed in `modules/home/common.nix`). Checks 16/17 pin the architecture and token-economy behavior.

When changing OpenCode configuration, skills, auth or token economy, read `modules/opencode/README.md` for the source-of-truth paths, deployment steps and runtime caveats. Tokens stay in OpenCode's native auth state, never in the repo or pass.

### Kernel Policy
Both machines share one kernel module (`modules/kernel/kernel.nix`) that rebuilds `linuxPackages_cachyos-lto` through chaotic-nyx's `cachyOverride` with `_processor_opt = "NATIVE"` (`-march=native`): each host compiles its own kernel locally, tuned for its own CPU (Zen 5 + AVX-512 on desktop; the Framework laptop uses its own CPU). ThinLTO, `-O3`, BORE + sched_ext are kept; CPU mitigations untouched; `DEBUG_INFO_BTF` stays on for scx/BPF. See `CONTEXT.md` and `docs/adr/0001-kernel-optimization-policy.md`.

---

## Build Commands
```bash
# Build and switch to a specific configuration
nixos-rebuild switch --flake .#hostName  # e.g., framework or desktop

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
nixos-rebuild boot --flake .#framework && reboot

# Runtime verify after boot:
xz -dc /proc/config.gz | grep CONFIG_X86_NATIVE_CPU   # must print CONFIG_X86_NATIVE_CPU=y
```

## Important Variables & Paths

**Niri:**  
- `~/.config/niri` is a runtime symlink to the repo's `modules/niri/niri/` (out-of-store link, not a store copy — so the gitignored `layout.kdl` is included); the path is the `niriRepoPath` option (defaults to the repo location, overridable per host)
- Window management layout: `modules/niri/niri/cfg/layout.kdl` (gitignored because it's machine-specific and synced via Syncthing)

**GPG:**  
- Identity keypair: one shared PGP identity (`lucien@posteo.com`), primary key on the Framework laptop, subkeys exported to the desktop over the tailnet (see `scripts/security-wizard.sh`)
- Revocation certificate: `~/.gnupg/openpgp-revocs.d/`

**sops age keys:** removed with sops-nix — re-introduce with sops-nix if a system secret appears  
**pass store:** `~/.password-store` per host  

**Security wizard:** `scripts/security-wizard.sh` — run for credential rotation, runtime verification probes, GUI password setup, and Codeberg repo recreation.

---

## Limitations & Things to Be Aware Of ⚠️
1. **Syncthing runtime config is per-machine**: Each machine has its own Syncthing config directory (`hyjing/syncthing_config/`) — GUI credentials and runtime folder settings are not shared automatically. The Nix-side pairing (folders, GUI loopback) is declared once in the pairing module; peers derive from the mesh declaration.  
2. **Syncthing GUI is loopback-only**: use `ssh -L 8384:127.0.0.1:8384 <host>` from the other machine
3. **Niri layout is device-specific** (`layout.kdl` gitignored): sync happens but the file doesn't — this is by design since layouts differ between screens
4. **Local model serving is desktop-only and tailnet-exposed**: Ollama holds ~15.3 GiB of the desktop's 15.9 GiB VRAM while the Qwen3.6-35B-A3B model is loaded (it unloads five minutes after the last request; `ollama stop` is immediate). Loading it while other GPU-heavy apps are open can push it into a CPU offload with unusable speed. The Framework laptop does not run it — it reaches the desktop endpoint at `http://desktop:11434` over the tailnet (any tailnet device can; the API is unauthenticated)
5. **Honkai Star Rail launcher** is available in flake output but not enabled by default — opt-in in `home.nix`
6. **Kernels are self-built (NATIVE)**: uncached, machine-specific binaries — each host must compile its own config, never build the desktop config on the Framework laptop (see Kernel Policy above)
7. **mDNS/avahi (UDP 5353) is still open**: enabled by an upstream module (GNOME/CUPS stack), deliberately left in place; the firewall check pins the current allowlist so any future auto-opened port trips CI
8. **jj is the VCS**: commit with `jj commit`, then `jj bookmark move master --to @-`; plain git commits desync the working copy
9. **School VPN connection profile is runtime state**: created by `scripts/vpn-up.sh` on first run, not declared via ensureProfiles — NetworkManager forks any edited declarative profile and duplicates it on the next boot (ADR `docs/adr/0006-school-vpn-access.md`). Re-creating it from scratch is just `nmcli connection delete uiuc-vpn` + re-run `vpn-up.sh`.

---

## Conventions & Recommendations
- **New modules go under `modules/[service]/[name].nix`**: Use existing patterns (see `modules/system/common.nix`, `modules/ssh/ssh.nix`)  
- **Home config for individual users goes in `home.nix` files**, then add service imports if needed. The common home config (`modules/home/common.nix`) is the default; override by adding to host-specific home.nix  
- **Machine-specific options go only in that machine's default.nix** (e.g., host-only services or hardware quirks)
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
- **bypy-nix**: BaiduNetdisk client (`Huaiyuan-Jing/bypy-nix`)  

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
