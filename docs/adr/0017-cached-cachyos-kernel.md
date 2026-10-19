---
status: superseded by ADR-0018
---

# Shared cached CachyOS kernel replaces per-host compilation

Superseded on 2026-10-19 by [ADR 0018](0018-desktop-cached-znver4-kernel.md):
desktop uses the cached Zen 4 variant; other hosts retain the generic default.
The body below records the original shared-package decision.

On 2026-10-18 the user chose to stop compiling kernels on both hosts. This
supersedes [ADR 0001](0001-kernel-optimization-policy.md):
`modules/kernel/kernel.nix` now selects the unmodified
`inputs.chaotic.legacyPackages.x86_64-linux.linuxPackages_cachyos-lto`.
The NATIVE override and local structured configuration are removed.

The existing lock selects Linux **7.2.11**. The upstream configuration uses
`CONFIG_GENERIC_CPU=y` and `CONFIG_X86_64_VERSION=1`, supporting both the Intel
Framework Core Ultra Series 3 and AMD Ryzen desktop. It exceeds the Framework
hardware module's Linux 6.17 minimum and includes the `xe` and `amdgpu` drivers.
ThinLTO, sched_ext, CPU mitigations and BTF remain enabled. The kernel, modules
and development outputs were present in Chaotic's binary cache at selection.

Using Chaotic's own package set preserves its dependency graph and cache
identity. CPU-specific variants such as `znver4` cannot be shared with Intel;
custom generic-v3/v4 overrides would require rebuilding. The generic cached
variant trades per-CPU tuning for portable binaries and faster updates.

`checks/30-cached-kernel.nix` guards the evaluated package identity on every
host. Cache availability is a separate live check after lock updates; see
[`modules/kernel/README.md`](../../modules/kernel/README.md). Lanzaboote still
signs boot generations locally; signing and initrd assembly do not compile the
kernel. Existing generations remain usable for rollback.

Sources at the pinned revisions:
- [Chaotic kernel usage and binary cache guidance](https://github.com/chaotic-cx/nyx/blob/3b93149d825d4a8b6cc775d281298b65883e784e/README.md#cachyos-notes)
- [Generic LTO kernel configuration](https://github.com/chaotic-cx/nyx/blob/3b93149d825d4a8b6cc775d281298b65883e784e/pkgs/linux-cachyos/config-nix/cachyos-lto.x86_64-linux.nix)
