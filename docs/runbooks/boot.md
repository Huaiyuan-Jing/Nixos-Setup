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

## Storage latency check

Run from the checkout with at least 512 MiB available on the target filesystem.
Use a disposable file under the user cache, not `/tmp` (tmpfs), a raw device
or an existing file. The first pass writes 256 MiB and flushes it. Record the
4 KiB QD1 read and write percentiles separately; direct write completion is
not a durability measurement. Btrfs may buffer checksummed direct writes.

```sh
(
  set -eu
  cache=${XDG_CACHE_HOME:-$HOME/.cache}
  findmnt -T "$cache" -o FSTYPE,OPTIONS
  fio=$(nix build --no-link --print-out-paths ".#nixosConfigurations.$(hostname).pkgs.fio")
  dir=$(mktemp -d "$cache/fio.XXXXXXXX")
  trap 'rm -f -- "$dir/probe"; rmdir -- "$dir"' EXIT
  "$fio/bin/fio" --name=fill --filename="$dir/probe" --size=256M \
    --rw=write --bs=1M --end_fsync=1 --refill_buffers=1 --eta=never
  "$fio/bin/fio" --name=latency --filename="$dir/probe" --size=256M \
    --ioengine=psync --direct=1 --rw=randrw --rwmixread=80 --bs=4k \
    --io_size=64M --percentile_list=50:95:99 --eta=never
)
```

Correlate `/proc/pressure/io` with per-service `io.pressure` and changes in
`/proc/diskstats` over the same interval. A process waiting on an event ring
can coincide with high PSI while the NVMe devices are idle. Check `lsblk -D`
through each encrypted mapping before assuming that a scheduled `fstrim`
reaches the drives.
