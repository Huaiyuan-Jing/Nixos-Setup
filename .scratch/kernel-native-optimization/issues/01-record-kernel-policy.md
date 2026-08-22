# 01: Record the kernel optimization policy (CONTEXT.md + ADR-0001)

**What to build:** Repo-level documentation of the settled kernel optimization policy: a domain glossary defining the terms `kernel optimization policy`, `march target`, `cachyOverride`, and `self-built kernel`, plus one ADR recording the decision to run self-built NATIVE cachyos-lto kernels on all devices (uncached, per-CPU ISA tuning, mitigation-preserving) and the trade-off that motivated it.

**Blocked by:** None (can start immediately).

**Status:** resolved

- [x] Domain glossary exists at the repo root and defines the four agreed terms, free of implementation details
- [x] ADR-0001 exists in the ADR directory, marked Accepted, covering: self-built NATIVE kernels on both machines, the nyx-cache ceiling (znver4) that forced self-builds, the compile-time cost, and the rule that each host builds only its own config
- [x] Both files use the documented CONTEXT/ADR formats from the domain-modeling skill

## Comments

Done in working tree: `CONTEXT.md` glossary (five terms; "cached kernel" added as the antonym of "self-built kernel") and `docs/adr/0001-kernel-optimization-policy.md` with `status: accepted` frontmatter. Definitions kept free of implementation details per review feedback.

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
