# Boot and storage

After a kernel or lock change, verify both cache targets without allowing
local or remote compilation:

```sh
nix build '.#nixosConfigurations.framework.config.boot.kernelPackages.kernel^*' \
  '.#nixosConfigurations.desktop.config.boot.kernelPackages.kernel^*' \
  --no-link --max-jobs 0 --builders ''
```

## Switching safely

1. Work on one host at a time. Start from a normal boot with its system
   profile intact. Lanzaboote matches the booted path to a generation,
   not necessarily the parent of a booted specialisation.
2. Check `findmnt --mountpoint /boot -no UUID,FSTYPE,OPTIONS` against the
   host's hardware configuration. Only trust `df -h /boot` once the correct
   ESP is mounted `vfat,rw`. New files are installed **before** pruning.
3. After switching, use `sudo bootctl --no-pager list` to confirm the new
   entry, signed passphrase entry and previous working pair. After reboot,
   check `uname -r`, `readlink -f /run/booted-system/kernel` and
   `sudo bootctl --no-pager status` (current entry and Secure Boot).
4. On `ENOSPC`, keep the host running. Compare `readlink -f /run/current-system
   /run/booted-system /nix/var/nix/profiles/system` before retrying: the
   profile may already have advanced. Preserve the ESP backup and error
   output. Do not manually delete boot files.

## Desktop recovery

The root pool spans **both encrypted SSDs**. Single-profile data has no
redundancy. Keep both attached and use a signed generation that unlocks
both before mounting root. For manual unlock choose `pool-passphrase`.
Generations 1–7 and legacy installer stubs cannot recover this pool.
Framework's separate manual entry is `disk-passphrase`.

Check `lsblk -f`, `findmnt -t btrfs,vfat`, `sudo btrfs filesystem show /`,
`sudo btrfs device stats /` and `swapon --show`. Disk swap is a separate
encrypted partition; old swapfile migration instructions do not apply.
Before removing the Samsung, the T-FORCE must have enough allocatable
space and Btrfs device removal must finish successfully.

Keep working passphrases, tested external rescue media and protected
off-pool header backups. Desktop ESP snapshots in `/var/backups/desktop-boot/`
are local copies, not independent recovery media.
