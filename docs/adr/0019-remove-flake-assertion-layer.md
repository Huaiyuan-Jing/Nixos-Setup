---
status: accepted
---

# No flake assertion layer: the configuration is the declaration

On 2026-11-15 the user asked to remove `checks/` from the repository. The
argument: this is a declarative system, so a check that reads the evaluated
configuration and compares it against the value the module just wrote proves
nothing, and every later configuration change has to be paired with editing the
check that copied it.

That held on inspection. All 41 checks were `pkgs.runCommand "check-NN" { ok =
assert...; } "touch $out"`: the assertion ran at evaluation time and the
derivation was empty. Most restated a literal from the module itself
(`nix.gc.dates == ["weekly"]`, the `zsh-abbr` table, the MIME maps) or kept a
tombstone for something already deleted (`no-ollama`, `no-helix`,
`no-litellm`, `no-local-models`). Eight files carried real runtime probes — ZLE
key bindings, `gio` MIME resolution, OpenCode startup, Yazi/Piper/Glow rendering
— but a probe only runs when its derivation is **built**, and the repo's only
gate was `nix flake check --no-build`, so those probes never executed. The layer
cost about 2,000 lines of Nix plus a reference in roughly 30 documentation files.

The `checks` flake output, the registration block in `flake.nix` and every file
under `checks/` are removed, together with the helper scripts only they used.
`update` no longer starts a background evaluation; it rebuilds the current host
and commits `flake.lock` only if the switch succeeded. A host is therefore only
evaluated when it is switched, which is the one place a broken configuration has
to fail anyway; after a `nixpkgs` bump, `nix flake check --no-build` still
evaluates both hosts on demand (it validates `nixosConfigurations` even with no
checks defined) and catches option typos, type conflicts, failed `assertMsg`,
missing imports and upstream option churn.

What the layer did catch that nothing catches now: cross-host divergence
(Syncthing folder maps, the shared OpenCode config) and the cached-kernel
`drvPath` identity. Both are visible by reading the one declaration each derives
from, and the kernel cache check is a documented manual command in
[`modules/kernel/README.md`](../../modules/kernel/README.md). Statements in
earlier ADRs that say "check NN pins X" are historical: they describe what was
true when written, not a guarantee that still exists. Do not reintroduce an
assertion file for a configuration decision; record the decision in an ADR or a
module README instead.
