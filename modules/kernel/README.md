# Cached CachyOS kernels

All hosts use unmodified packages from Chaotic's own `legacyPackages`,
preserving upstream binary-cache identity:

| Host | CPU | Kernel package |
| --- | --- | --- |
| desktop | Ryzen 7 7800X3D (Zen 4) | `linuxPackages_cachyos-lto-znver4` |
| framework | Core Ultra 5 325 | `linuxPackages_cachyos-lto` (generic x86-64) |
| Other hosts | Compatible x86-64 CPU | `linuxPackages_cachyos-lto` (generic default) |

`kernel.nix` supplies the generic default with `lib.mkDefault`; only
`hosts/desktop/default.nix` selects the published Zen 4 variant. Neither choice
uses `cachyOverride` or a local kernel configuration. `flake.lock` pins the
versions (both 7.2.11 when this policy was adopted).
See [ADR 0018](../../docs/adr/0018-desktop-cached-znver4-kernel.md).

## Verify and deploy

```sh
nix flake check --no-build
nix eval '.#nixosConfigurations.framework.config.boot.kernelPackages.kernel.version'
nix eval '.#nixosConfigurations.framework.config.boot.kernelPackages.kernel.cachyConfig.mArch' # null = upstream generic target
nix eval '.#nixosConfigurations.desktop.config.boot.kernelPackages.kernel.cachyConfig.mArch' # "ZEN4"

# Fetch every kernel output, failing rather than compiling on a cache miss.
# Check both variants after a lock update.
nix build '.#nixosConfigurations.framework.config.boot.kernelPackages.kernel^*' \
  '.#nixosConfigurations.desktop.config.boot.kernelPackages.kernel^*' \
  --no-link --max-jobs 0 --builders ''

# Run on each target host. Switch applies Home Manager changes immediately;
# reboot activates the new kernel and initrd.
sudo nixos-rebuild switch --flake ".#$(hostname)"
sudo reboot
```

Each host must keep Chaotic's exact upstream derivation and target (Zen 4 only
on desktop, generic elsewhere), the Linux 6.17 minimum and Chaotic cache
enablement. `nix flake check --no-build` evaluates both hosts; it cannot prove
that a remote cache is currently reachable, so the cache-only build above
checks that separately. If it fails, inspect the
[upstream cache troubleshooting guide](https://github.com/chaotic-cx/nyx#why-am-i-building-a-kernel-basic-cache-troubleshooting)
before rebuilding. Local initrd generation, module aggregation and SecureBoot
signing are expected even with a cached kernel.

After reboot, compare the booted kernel with the configured store output:

```sh
uname -r
readlink -f /run/booted-system/kernel
nix eval --raw ".#nixosConfigurations.$(hostname).config.boot.kernelPackages.kernel.outPath" # append /bzImage
```
