# Desktop SSD migration checkpoint — 2026-11-29

## Standard boot management after migration

Both hosts use the standard Lanzaboote installer with a four-generation
limit and weekly Nix GC for profiles older than 14 days. The temporary
Desktop migration installer has been retired from the configuration. The
signed `pool-passphrase` (Desktop) and `disk-passphrase` (Framework) recovery
entries remain. They are separate from the original installer.

Deploy one host at a time, starting with Desktop. Begin from a recent normal
boot with its system profile link intact: upstream Lanzaboote matches the
booted path to a generation profile, not the parent of a booted specialisation.

1. Run `findmnt --mountpoint /boot -no UUID,FSTYPE,OPTIONS`. Proceed only
   when it reports the expected `vfat` partition mounted `rw`: Desktop
   `25A7-A2B2`, Framework `51D3-2448`. Without a mounted ESP, `df -h /boot`
   may show the root filesystem instead.
2. Check `df -h /boot` against the candidate's space needs. Lanzaboote
   installs new files **before** pruning. If the mount or space check fails,
   stop before switching.
3. Switch the host with `sudo nixos-rebuild switch --flake '.#desktop'` or
   `'.#framework'` as appropriate. Run `sudo bootctl --no-pager list` and
   confirm the new default generation and its signed passphrase entry
   alongside the previous signed pair. Desktop's immediate fallback is
   generation 18 and `18-pool-passphrase`, not the old installer.
4. Reboot into the new default entry. Check `uname -r` and
   `sudo bootctl --no-pager status` for the expected kernel, current entry
   and Secure Boot enabled. Finish these checks before moving to the other host.

If switching fails with `ENOSPC`, keep the host running. Compare
`readlink -f /run/current-system /run/booted-system /nix/var/nix/profiles/system`
before retrying; a failed switch can already have moved the profile. Preserve
the error output and ESP backup rather than removing boot files by hand.

The 2026-12-02 Desktop rehearsal verified all staged signatures, kept the
booted generation 18 and its recovery entry, and needed only about 1.4 MiB
with 445 MiB free before pruning. The verified pre-cutover ESP backup is in
`/var/backups/desktop-boot/standard-preflight.ymnGHbi1/original`; older
migration backups remain separate under `/var/backups/desktop-boot/`.
Standard Lanzaboote prunes the generation 1 installer and its payloads.
A legacy Type #1 menu entry or trial stub may remain visible without its
payload; do not use either to recover the expanded Btrfs pool.

## Historical migration checkpoints

The commands below record what was done during the migration; they are not
current procedures. Superseded one-off scripts were removed.

**Storage migration checkpoint: Generation 8, two encrypted Btrfs members.** The T-FORCE
root and 476.92 GiB Samsung mapper now share FSID
`757a658d-afd6-4c5e-97ba-55c23d13551d`: 4.12 TiB total, single data,
DUP metadata/system, zero device errors at addition, no balance. Disk swap
remains separate. Generation 8 booted without disk prompts with all three
LUKS mappings **before** adding Samsung. After addition, another physical
boot of the default Gen 8 entry reached Niri with Secure Boot enabled.
The initrd logged registration of both decrypted members before mounting
root; `/`, `/home` and `/nix` had the original FSID, disk swap was active,
missing capacity was zero and all ten device error counters were zero.
Manual fallback is installed and its initrd checked, but it has not been
booted against the expanded pool. `hosts/desktop/encrypted-pool.nix` orders
both pool unlocks and Btrfs discovery before mounting `/`. The normal entry
uses TPM (SHA-256 PCR 0+7), with Niri as default; `8-pool-passphrase` is the
signed manual recovery entry. **Do not use generations 1–7 as a rollback for
the expanded root**: they do not declare the second member. Keep both disks
attached; intentional removal requires enough allocatable space on T-FORCE
and a successful Btrfs device removal before disconnecting Samsung.

**Historical single-disk checkpoint: generation 2 booted; physical Niri session working.**
Booted, running and profile paths match the declared Desktop `180pggsa…`;
kernel `7.3.6-cachyos`, systemd-boot entry `nixos-generation-2-…`,
Lanzaboote stub 1.2.0. After enabling Secure Boot in firmware, another
physical boot reached this same generation on `7.3.6-cachyos`: efivars
reported `SecureBoot=1`, `SetupMode=0` and bootctl reported `enabled (user)`.
Niri was active and IllinoisNet connected. Secure Boot acceptance passed.
Generation 1 was the single-disk fallback, now superseded. The owner logged into Niri; Niri IPC confirmed the H24T27
on DP-3. Restored the documented host-local layout, then confirmed the live
mode changed from 59.951 Hz to 2560×1440 at 100.001 Hz, scale 1.25, VRR on.
Niri, swayidle, Home Manager, NetworkManager, Docker and EasyEffects active;
no failed system or user units. `virsh -r -c qemu:///system list --all`
succeeded. Encrypted partition swap and zram are active. On eduroam, HTTPS
returned 200 with certificate validation. Earlier IllinoisNet checks and
the failed login under the transient configuration are recorded below.

**Identity recovery blocked on source media:** no SSH host keys,
`authorized_keys`, old Syncthing cert/key pair or Tailscale state found in
the expected live locations. The mounted KEYBACKUP showed the sbctl archive;
the old 2 TB system disk is not enumerated. The other internal 476.9 GiB
encrypted disk was not opened or assumed to contain a backup. sshd,
syncthing and tailscaled initially reported inactive. The owner later approved
fresh Tailscale enrollment only. Browser login and device approval completed:
`Running`, online, Desktop IPv4 `100.105.129.124`; mesh declaration updated.
The active and persistent system profiles both reached `jbq0c8dg…`; signed
boot installation retained installer recovery assets and firmware settings.
No peer or old node was removed. The owner subsequently authorized fresh
SSH host keys and a new Syncthing identity. The live and persistent Desktop
system `hfyln3ia…` runs sshd and Syncthing. Verify the SSH Ed25519 host
fingerprint locally with `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`
before updating client trust; authorize only intended client public keys.
The new runtime Syncthing ID matches `mesh.json`, the GUI listens on
127.0.0.1:8384, and the three existing folder IDs are configured. The new
GUI password is temporarily in `~/.config/syncthing/gui-password` (0600)
until pass is restored. External peers must accept the new ID; none were
connected at first verification. Do not recreate folder IDs or delete data.

**Migration deployment direction:** the owner requested one setup followed
by a normal reboot, with no more TTY copy/paste or iterative login trials.
The now-retired migration module initially set the Desktop compatibility
baseline, held GC, and selected GNOME for the first persistent boot.
The initial preserving hook staged and verified signed boot files without
pruning the live ESP to keep the generation 1 installer intact. That allowed
old files to build up until `/boot` filled; the hook was repaired for the
cutover to generation 18, then retired in favor of standard Lanzaboote.

The retired `prepare-restart` script performed the initial cutover through a
GNOME polkit prompt. It built the declared Desktop with the locked Zen 4
kernel, installed a new profile with `boot` rather than `switch`, and left
the running GNOME session and firmware state unchanged.

**Deployment completed:** the GUI-authorized operation built the exact
declared Desktop and ran its preserving boot installer. Both signed
generation stubs and both boot managers passed signature verification.
All installer recovery assets were retained, and firmware-variable hashes
were unchanged. The root operation reported READY. Independent profile
checks confirmed default `180pggsa…`, original generation 1 `ygpzyr71…`,
and unchanged current runtime `ygpzyr71…`; SecureBoot remains 0.
Backups: `/var/backups/desktop-boot/cutover.Ye3oEwPA` and
`/var/backups/desktop-boot/deploy.2Zv9Sa2g/original`.
No automatic reboot was initiated. Generation 1 was kept as the rollback
entry for that single-disk cutover (GNOME, kernel 6.18.65, systemd-boot and no
Secure Boot enforcement). Its migration-time GC hold and recovery role are
superseded; use the signed entries in the current procedure above.

| Area | Evidence and disposition |
|---|---|
| Storage | New 3.7 TiB NVMe: 1 GiB ESP, single-member LUKS/Btrfs (top-level root, `home`, `nix`), separate 68.1 GiB active encrypted swap. Hardware module also includes the installer's separate swap unlock. Other 476.9 GiB NVMe is unmounted; leave it alone. Old pool member and swapfile declarations retired. |
| Network | IllinoisNet active; both campus profiles report `tls`, CA paths and `wireless.illinois.edu` suffix. Priorities 40/30; hotspot manual and metered. No credential material belongs in a derivation. |
| Graphics | 7800X3D; 61 GiB visible RAM. Intel `8086:e223` on `xe` drives DP-3 (H24T27); discrete `1002:7590` and integrated `1002:164e` both on `amdgpu`. The second AMD card is already installed. Keep per-app selection. |
| Direct reuse | GNOME fallback, PipeWire, NetworkManager; subsequently Niri/Xwayland, Home Manager, Zsh, Ghostty, Nixvim, project devShells, rootless Docker/libvirt and GPU userspace. No active local model server or repository-wide Cargo cache requirement. |
| Adapt before activation | Pinned kernel/cache, signed boot and mesh identities. Confirm new installation's 26.11 system baseline for Desktop only before changing the repository value; retain home version. No shared refactor required. |

## Verified and next actions

1. The installed nixpkgs channel + original installer configuration, substituting
   the repo hardware module for the generated hardware and separate swap unlock,
   built **the exact `/run/booted-system` store path** (`ygpzyr71…`). Both flake
   hosts passed `flake check --no-build --no-update-lock-file`.
2. A local stage-1 candidate in `.scratch/desktop-reinstall/stage1/` built
   (`l75da3mv…`): same installation except hostname `desktop` and the enrolled
   Wi-Fi directory rule. **Temporarily activated and verified**: `hostname`
   and the static hostname are `desktop`, `/run/current-system` is `l75da3mv…`,
   booted and default generations remain `ygpzyr71…`. No failed system units;
   IllinoisNet stayed active, both campus priorities and the manual metered
   hotspot persisted, mounts and 68.1 GiB swap match baseline. Cache.nixos.org
   and Codeberg returned HTTPS 200 with certificate verification; illinois.edu
   returned TLS issuer error 20 with the identical generation-1 CA bundle.
   No trust settings changed. If unexpected, return
   with `sudo /nix/var/nix/profiles/system-1-link/bin/switch-to-configuration test`;
   boot default is unchanged. Never enter a password into agent chat.
3. Once stage 1 passes, build a Desktop-only kernel/firmware candidate. Keep
   systemd-boot initially; arrange a local reboot with LUKS unlock and Gen 1
   available in the menu. Verify mounts, swap, connectivity, GPU drivers and
   clean shutdown/reboot before progressing. Signed boot is a separate
   checkpoint requiring the owner's signing material and firmware decisions.
4. Then build and test desktop/HM: Niri session + outputs, Xwayland, input,
   sound, Vulkan on both discrete GPUs, Intel VA/OpenCL/Level Zero, terminal,
   devShell, containers and editor. The ignored Niri layout was missing;
   an empty host-local override (comment only) now allows compositor defaults.
   Measure before restoring the old 100 Hz/scale rule. See `desktop-gpu.md`.
5. Restore identities/data before enabling sync or remote access: verify old
   Syncthing certificate/key, folder data and GUI password, Tailscale identity,
   SSH host/user keys and authorized keys, PGP subkeys/pass, GitHub access (`gh auth login`),
   VPN and provider auth, browser profiles, app presets and any VM/container
   data. Directory presence alone does not establish that a key was restored.
   Do not create replacement identities silently. Final acceptance includes
   independent campus connections, service health and generation rollback.

### Secure Boot checkpoint (before changing the bootloader)

The USB labelled `KEYBACKUP` was remounted read-only. It contains a
passphrase-encrypted `sbctl.tar.gpg`, not an extracted directory. The outer
GPG packet is AES-256 with integrity protection. The owner decrypted the
archive in root-only tmpfs. VFAT permissions on the encrypted file do not
describe the archived permissions.

UEFI reports SecureBoot=0 and SetupMode=0. Its signature lists contain one
PK, four KEK certificates and eight db certificates, including Microsoft and
Gigabyte trust entries. PK, KEK and db each matched both the private key's
public component and an entire DER certificate in the corresponding firmware
list. The owner reported `RESTORED` after the disposable EFI sign/verify
probe. Confirmed `/var/lib/sbctl` is `root:root` mode 0700; only GUID and the
three key/certificate pairs were restored. Old signing records were not
imported. The locked Desktop configuration selects sbctl 0.18 and points
Lanzaboote to this runtime bundle. No firmware or ESP writes were made.

Stage 1's kernel, modules, firmware, NetworkManager, wpa_supplicant and
display-manager units match generation 1. Next: before installing a signed
generation, rehearse the locked Desktop Lanzaboote installer on both real
bootspecs in a **new directory under `/run`**. The rehearsal calls its image
installation command rather than `switch-to-configuration`; it does not
install an EFI entry, write `/boot`, or create a system generation. Check
both generation-specific stubs and the primary and fallback boot managers
against the restored db certificate. Final boot acceptance remains separate.
The successful disposable probe does **not** establish that the current ESP
or the unsigned installer generation will boot with enforcement enabled.

**Offline result:** the owner ran the locked installer rehearsal and reported
`PASS: two generation stubs and both boot manager paths verified offline.`
The signed-boot baseline then built at `l9m955hw…` (local expression
`.scratch/desktop-reinstall/signed-baseline.nix`). Kernel, initrd, kernel
modules and firmware are identical to running stage 1. Its actual install
hook is lzbt 1.2.0, disallows unsigned installation and uses the restored db
key at runtime. The candidate is not installed. The live ESP still boots
generation 1. Before any approved deployment, back up the live ESP on the
encrypted root and compare the proposed tree to the original. Lanzaboote
collects unreferenced files under `EFI/nixos`: do not point it directly at
the live ESP for a first migration. Stop on any unapproved removal or
overwrite. Keep firmware enforcement off through the first boot test.

Live-tree preflight passed: all four signatures verified and every original
ESP file hash stayed unchanged. A verified copy is on encrypted root under
`/var/backups/desktop-esp.ZeqmPQKY`. A full installation would replace both
boot managers and `loader.conf`, and remove the installer kernel, initrd and
`.extra-files` from `EFI/nixos`. This would break the original menu entry.
Do not deploy that diff. Proposed first hardware test (pending owner approval):
add the candidate's verified kernel and initrd and a separately named signed
stub at `EFI/DesktopTrial/DesktopTrial.efi`, outside boot menu autodiscovery.
Leave the current boot default, original files and firmware alone. Boot this
file once via a firmware file picker if available; otherwise arrange an
explicit one-time launch separately. Rebooting normally returns to generation 1.

Owner approved **only** these three live ESP additions. Local sudo is
used: `stage-one-shot` reported two signature verifications and PASS.
The trial stub and both payloads are on the ESP; every original file still
matched the verified backup. BootOrder and generation 1 are unchanged.
Pre-reboot userspace candidate: `.scratch/desktop-reinstall/userspace.nix`
extends the pinned Desktop and Home Manager with the exact running kernel,
installer stateVersion 26.11 and unchanged home stateVersion 24.11. Only in
this temporary candidate, hold Syncthing pairing/activation, SSH, Tailscale
and automatic GC until identities and rollback are ready. The 47 enabled HM
file target paths had no pre-existing exact-path collisions before build.
Build output: `.scratch/desktop-reinstall/userspace-system`; do not test
until the build passes and root reviews dry-activation for session/network
disruption. This is a temporary runtime test, not the signed trial bootspec.
The candidate's pinned Niri validated the actual repo configuration including
the local layout. Candidate evaluation confirmed wpa_supplicant, no NM
ensureProfiles and the existing Wi-Fi certificate directory rule. All three
physical GPUs enumerated separately through Vulkan on the running baseline
(see `desktop-gpu.md`); the candidate driver stack still needs runtime tests.

Userspace system **built**, `6378l4kd…`, with the booted kernel. Smoke tests
from the candidate: configured Nvim started headless (0.12.6), jj 0.47.1,
Ghostty 1.4.0 and virsh 12.8.0. Home Manager's system unit is present.
Not activated. Next run `sudo .scratch/desktop-reinstall/userspace-system/bin/switch-to-configuration dry-activate`
and review service and session disruption before `test`. Restoring the stage-1
system does not undo user files already linked by Home Manager.

**Userspace test activated**, boot default still generation 1. Guarded test
passed campus TLS/HTTPS, firewall, HM and display-manager checks. With the
new graphics stack all three Vulkan selectors worked, Intel OpenCL named
the Arc Pro B70, Level Zero `zeInit(1)` returned 0 (one driver), and VA-API
loaded iHD. Docker's user socket reported `name=rootless`; PipeWire,
WirePlumber and EasyEffects were active. Current GNOME login predates the
render/libvirtd groups. GNOME does not implement swayidle's idle protocol:
the original unit failed five times. Applied Desktop-only HM condition for
the Niri session; GNOME now skips the unit, with no failed user units.
Next: save work, log out and select Niri in GDM (no reboot); verify outputs,
lock/idle, new groups and libvirt in that actual session. If Niri isn't in
the greeter, use GNOME fallback and diagnose the retained GDM process.

## Failed Niri login: retained GDM session catalog

The owner reported a blank/unresponsive login, then rebooted into installer
GNOME. Persistent journal at 00:41:20 records the attempted login as
`type 'x11'`, immediately followed by `Session never registered, failing`.
There are no niri.service or Niri compositor log entries for that attempt.
The old display-manager process was explicitly not restarted by `test`:
its immutable startup `XDG_DATA_DIRS` points at a desktop catalog containing
only GNOME. The candidate catalog contains Niri as Wayland. GDM 51's
`get_system_session_dirs` uses these startup directories, and
`update_session_type` chooses X11 if its Wayland lookup fails. This is the
evidence for fixing session discovery first, not changing GPU selection.

Bounded nested Niri test under current GNOME: exit 0, IPC returned a
1280x800/60 Hz winit output, then compositor quit cleanly. This proves a
working nested renderer/IPC, **not KMS session startup or the full desktop**.
The one-off logs from `.scratch/desktop-reinstall/niri-failure/` were removed.

Updated userspace candidate `zx4053gp…` built with the existing swayidle
session fix, the exact installer kernel and a catalog containing Niri.
The retired `retry-niri-from-tty` helper prepared a temporary GDM restart
with rollback to installer GNOME. It did not write the ESP or change the
boot profile. The later physical Niri acceptance is recorded above.
