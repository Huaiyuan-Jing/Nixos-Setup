# Desktop swap

**4 TB installation (2026-11-29):** disk swap is a dedicated LUKS mapping,
declared alongside the root and ESP in `hosts/desktop/hardware-configuration.nix`.
Verify with `lsblk -f`, `findmnt -t btrfs,vfat` and `swapon --show`.
The following notes describe the retired SSD only; do not apply its
provisioning, partition changes or recovery instructions to this installation.

## Historical 2 TB installation

`hosts/desktop/default.nix` selects `/swap/swapfile`: a **64 GiB** disk-backed
swap file, priority **0**. Shared zram stays at **20%** of RAM, priority **5**.
Disk swap is owned by the host configuration; the generated hardware file has
no swap-partition entry, and initrd unlocks only the two Btrfs members.

## Allocation is runtime state

Desktop's root Btrfs spans two LUKS devices with `DATA,single`. Each swap file
must have all its extents on **one device**, even though the filesystem has two.
Ordinary `btrfs filesystem mkswapfile` allocation can cross devices and fail
at `swapon`; retrying does not guarantee suitable placement.

Keep the file root-owned, mode `0600`, NOCOW, fully allocated and exclusive
(no reflink/snapshot references). `/swap` is a root-owned `0700` Btrfs subvolume,
separate from the `/home` Snapper snapshots. Underlying LUKS encrypts the swap.

The Nix declaration deliberately omits `size`: activation must use an already
validated file, rather than silently allocating a replacement across devices.
If the file is lost, provision and verify its placement before switching.

Online provisioning can assemble a file from preallocated NOCOW file ranges on
one device using `FICLONERANGE`. Close and unlink every source file, commit the
filesystem transaction, then verify that the destination has no shared extents,
holes or changed placement before formatting and enabling it. The one-time
desktop helper and its tests are local under `.scratch/desktop-swap/`; they are
not deployed by Nix.

Initial online provisioning selected device **1** and verified **64 GiB** of
swap covering exactly **64 GiB** of data block groups, after a successful
4 MiB activation probe.

## Verify and deploy

```bash
sudo stat -c '%n: %s bytes, %a, %U:%G' /swap/swapfile
sudo btrfs inspect-internal map-swapfile /swap/swapfile
swapon --show --bytes
nix flake check --no-build
```

Expected file size: **68719476736** bytes. With 4096-byte pages, `swapon` reports
**68719472640** usable bytes. Inspect diagnostics from `map-swapfile`: some
versions print `ERROR` while returning zero. Actual successful `swapon` and the
entry in `/proc/swaps` are required before replacing the existing disk swap.

After the file is active, apply the host configuration with
`sudo nixos-rebuild switch --flake '.#desktop'`. Verify that the active disk swap
is the 64 GiB file and that zram remains active. Swap activation itself needs
no reboot.

## Reclaimed swap partition

On 2026-10-30, the former `nvme0n1p3` was reclaimed online by extending
`nvme0n1p2` to its former end, adding **9448931328 bytes (about 8.8 GiB)** to
Btrfs. This preserved the EFI partition, GPT disk/partition UUIDs and the
root partition's starting sector **2101248**. Root's LUKS UUID stays
`4c48651d-7fe3-47ce-9c2e-4e4433cacdc7`. Growth proceeds outside-in: GPT partition,
kernel partition view, LUKS mapping, then Btrfs **device 1**. Each layer must
report the expected new size before proceeding to the next.

Verified final sizes: `p2` is **1999323058176** bytes; its LUKS mapping and
Btrfs device 1 are **1999306280960** bytes. Btrfs device 2 remains
**512092344320** bytes. The 64 GiB swap file and zram stayed active throughout;
no reboot was needed.

The pre-change GPT sectors, text/JSON tables and both affected LUKS headers are
backed up under `/var/backups/desktop-swap-reclaim/backup-EUlcMDLK/` (root-only).
The one-time helpers live in `.scratch/desktop-swap-reclaim/`. Install the initrd
without the old swap unlock entry before removing the partition. If the kernel
rejects an online partition update, stop before growing the mapping/filesystem.
The updated generation was installed and verified as the default boot entry.
Older boot generations can still require the deleted swap device; remove that
unlock declaration and rebuild before using one as a rollback target.
After Btrfs has grown, restoring the old partition table alone would truncate
the filesystem; these backups are recovery inputs, not an automatic undo.

## Maintenance

Active swap pins entire Btrfs block groups, which scrub and balance skip,
including other files in those groups. Provision densely and inspect the
pinned coverage; a separate subvolume prevents snapshot conflicts but does not
isolate block groups. Plan enough RAM or alternate swap before temporarily
disabling this file for filesystem maintenance. Re-verify placement before
re-enabling it after relocation or snapshot operations.

Sources: [Btrfs swap-file constraints](https://btrfs.readthedocs.io/en/latest/Swapfile.html),
[Btrfs filesystem resizing](https://btrfs.readthedocs.io/en/latest/btrfs-filesystem.html),
[cryptsetup resize](https://man7.org/linux/man-pages/man8/cryptsetup-resize.8.html),
[FICLONERANGE](https://man7.org/linux/man-pages/man2/FICLONERANGE.2const.html).
