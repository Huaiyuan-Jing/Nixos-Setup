# Desktop SSD migration checkpoint — 2026-11-29

Generation 1 is the recovery system: GNOME, kernel 6.18.65, systemd-boot,
Secure Boot disabled, installer stateVersion 26.11. The repo's full host still
selects Lanzaboote and system.stateVersion 26.05 (Home Manager 24.11).
Do not switch directly to it. The original `/etc/nixos` and both Wi-Fi
profiles remain in place. Keep generation 1 rooted throughout migration;
do not run GC or allow the shared weekly GC to age it out.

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
   Wi-Fi directory rule. **Not activated**; even `dry-activate` requires root.
   From the repo run `sudo .scratch/desktop-reinstall/stage1/system/bin/switch-to-configuration dry-activate`.
   If the preview only affects the expected hostname/mDNS/tmpfiles services,
   run the same command with `test`. Verify hostname, current-system link,
   Wi-Fi/HTTPS, mounts, swap and `systemctl --failed`. If unexpected, return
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
   SSH host/user keys and authorized keys, PGP subkeys/pass, Codeberg access,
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

Next: complete stage 1 temporary activation (above). Its kernel, modules,
firmware, NetworkManager, wpa_supplicant and display-manager units match
generation 1. Before installing a signed generation, rehearse signing the
actual boot artifacts on a staging ESP, and verify the signed recovery path.
The successful disposable probe does **not** establish that the current ESP
or the unsigned installer generation will boot with enforcement enabled.
