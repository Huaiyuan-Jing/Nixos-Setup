---
status: accepted
---

# Desktop uses cached Zen 4; other hosts use the generic kernel

On 2026-10-19 the user confirmed desktop has a Ryzen 7 7800X3D (Zen 4),
not the previously documented Ryzen 9900X, and Framework has a Core Ultra 5 325.
They selected Chaotic's published `linuxPackages_cachyos-lto-znver4` for desktop
and `linuxPackages_cachyos-lto` for every other host. This supersedes
[ADR 0017](0017-cached-cachyos-kernel.md)'s identical-package requirement while
retaining its cached-kernel policy.

The shared module supplies a generic `lib.mkDefault`; the desktop host module
sets its own package at normal priority. Both packages come unmodified from
Chaotic's `legacyPackages`, with no local configuration or CPU override, so
neither requires source compilation. At the existing lock both are 7.2.11;
the Zen 4 kernel, modules and development outputs are present in the cache.

Check 30 verifies desktop's exact upstream Zen 4 derivation and the generic
derivation for every other host. Cache checks after lock updates must cover
both variants. CPU mitigations and signed boot generations remain in place.
Deployment commands live in [`modules/kernel/README.md`](../../modules/kernel/README.md).

Source: [Chaotic's published LTO and Zen 4 variants](https://github.com/chaotic-cx/nyx/blob/3b93149d825d4a8b6cc775d281298b65883e784e/pkgs/linux-cachyos/default.nix).
