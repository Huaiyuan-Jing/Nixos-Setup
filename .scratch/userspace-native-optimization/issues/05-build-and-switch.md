# 05: Build and switch on both hosts

**What to build:** Build the full set on each host — each compiling its own machine-specific native copies, never the other host's — and verify the flags took effect. Produces a documented switch + rollback procedure for the owner to run at their discretion.

**Blocked by:** 04 - Widen the package set.

**Status:** wontfix

- [ ] The desktop builds its own copies (never built on the ThinkPad)
- [ ] The ThinkPad builds its own copies
- [ ] Each host verifies a rebuilt package actually carries the new native build
- [ ] Rollback (dropping the overlay/list) and switch steps are documented

## Comments

Not actioned: the zstd probe (03) returned NO-GO (~0% gain), so the build/switch rollout was cancelled. See ADR-0005 (status: rejected).
