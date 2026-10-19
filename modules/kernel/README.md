# Shared cached CachyOS kernel

`kernel.nix` selects Chaotic's unmodified `linuxPackages_cachyos-lto` from its
own `legacyPackages`, preserving the upstream binary-cache identity. Both hosts
use the same generic x86-64 binary: Intel Framework and AMD desktop need no
CPU-specific build. `flake.lock` pins the version (7.2.11 when this policy was
adopted); there is no separate version pin or local kernel configuration.
See [ADR 0017](../../docs/adr/0017-cached-cachyos-kernel.md).

## Verify and deploy

```sh
nix flake check --no-build
nix eval '.#nixosConfigurations.framework.config.boot.kernelPackages.kernel.version'
nix eval '.#nixosConfigurations.framework.config.boot.kernelPackages.kernel.cachyConfig.mArch' # null = upstream generic target

# Fetch every kernel output, failing rather than compiling on a cache miss.
# Both hosts resolve to the same package; run this once after a lock update.
nix build '.#nixosConfigurations.framework.config.boot.kernelPackages.kernel^*' --no-link --max-jobs 0 --builders ''

# Run on each target host. Switch applies Home Manager changes immediately;
# reboot activates the new kernel and initrd.
sudo nixos-rebuild switch --flake ".#$(hostname)"
sudo reboot
```

Check 30 verifies that each host resolves to Chaotic's exact derivation, uses
the generic target, meets the Framework's Linux 6.17 minimum and enables the
Chaotic cache. It cannot prove that a remote cache is currently reachable;
the cache-only build above checks that separately. If it fails, inspect the
[upstream cache troubleshooting guide](https://github.com/chaotic-cx/nyx#why-am-i-building-a-kernel-basic-cache-troubleshooting)
before rebuilding. Local initrd generation, module aggregation and SecureBoot
signing are expected even with a cached kernel.

After reboot, compare the booted kernel with the configured store output:

```sh
uname -r
readlink -f /run/booted-system/kernel
nix eval --raw '.#nixosConfigurations.framework.config.boot.kernelPackages.kernel.outPath' # append /bzImage; same output for desktop
```
