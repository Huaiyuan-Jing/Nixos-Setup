# Desktop swap

`hosts/desktop/default.nix` selects `/swap/swapfile`: a **64 GiB** disk-backed
swap file, priority **0**. Shared zram stays at **20%** of RAM, priority **5**.
The host override replaces the original swap-partition entry from the generated
hardware configuration. Its LUKS mapping remains available for rollback.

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
`sudo nixos-rebuild switch --flake '.#desktop'`. A switch removes the old disk
swap entry; verify that the active disk swap is the 64 GiB file and that zram
remains active. Swap activation itself needs no reboot.

## Maintenance

Active swap pins entire Btrfs block groups, which scrub and balance skip,
including other files in those groups. Provision densely and inspect the
pinned coverage; a separate subvolume prevents snapshot conflicts but does not
isolate block groups. Plan enough RAM or alternate swap before temporarily
disabling this file for filesystem maintenance. Re-verify placement before
re-enabling it after relocation or snapshot operations.

Sources: [Btrfs swap-file constraints](https://btrfs.readthedocs.io/en/latest/Swapfile.html),
[FICLONERANGE](https://man7.org/linux/man-pages/man2/FICLONERANGE.2const.html).
