# 04: Compile the desktop kernel on the desktop

**What to build:** The same full local build, but executed on the desktop machine only (never on the ThinkPad — `-march=native` must reflect the desktop's Zen 5 CPU). The build must succeed and the generated kernel config must show `CONFIG_X86_NATIVE_CPU=y` with the generic CPU option disabled. Booting is ticket 05.

**Blocked by:** 02

**Status:** ready-for-agent

- [ ] Repo changes are pulled onto the desktop
- [ ] `nix build` of the desktop system closure on the desktop exits 0 (expect ~30 min)
- [ ] The built kernel configfile contains `CONFIG_X86_NATIVE_CPU=y`
- [ ] The built kernel configfile does not contain `CONFIG_GENERIC_CPU=y`
- [ ] `CONFIG_DEBUG_INFO_BTF=y`, `CONFIG_SCHED_BORE=y`, `CONFIG_SCHED_CLASS_EXT=y` present (scx keeps working)

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
