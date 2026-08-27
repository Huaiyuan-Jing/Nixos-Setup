# 03: zstd probe

**What to build:** Commit the new files so nix sees them, then run the staged probe on one real host: measure the rebuild cascade with a dry-run of the system toplevel, build the overridden zstd, benchmark it with `zstd -b1` against the stock build, and confirm the flake check is green. Produces the numbers and the go/no-go decision that gate widening the list.

**Blocked by:** 01 - Native-packages option; 02 - Optimization check.

**Status:** ready-for-agent

- [ ] New files are committed so nix's flake snapshot includes them
- [ ] The dry-run reports how many derivations rebuild (the cascade count)
- [ ] `zstd -b1` on the overridden build shows a measured speedup versus stock
- [ ] `nix flake check --no-build` passes
- [ ] The cascade count and benchmark are recorded, with a go/no-go decision on widening
