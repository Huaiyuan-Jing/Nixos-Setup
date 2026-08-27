# 03: zstd probe

**What to build:** Commit the new files so nix sees them, then run the staged probe on one real host: measure the rebuild cascade with a dry-run of the system toplevel, build the overridden zstd, benchmark it with `zstd -b1` against the stock build, and confirm the flake check is green. Produces the numbers and the go/no-go decision that gate widening the list.

**Blocked by:** 01 - Native-packages option; 02 - Optimization check.

**Status:** resolved

- [x] New files are committed so nix's flake snapshot includes them
- [x] The dry-run reports how many derivations rebuild (the cascade count)
- [x] `zstd -b1` on the overridden build shows a measured speedup versus stock
- [x] `nix flake check --no-build` passes
- [x] The cascade count and benchmark are recorded, with a go/no-go decision on widening

## Comments

Result: NO-GO. `zstd -b1` 667.5 vs 657.0 MB/s, `-b3` 356.6 vs 359.2 MB/s (stock marginally faster), decompression ~identical — ~0% gain. The cascade is real (nix + systemd depend on zstd). Decision recorded in ADR-0005 (status: rejected).
