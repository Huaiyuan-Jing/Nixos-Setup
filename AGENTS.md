# Development principles

## Make changes at the source

- Treat the evaluated Nix configuration as the source of truth for intended behavior.
  When a running host differs, check which generation is active and what the application
  stores at runtime before changing defaults. Check for pending activation or a
  required service restart before treating a mismatch as a configuration bug.
- Edit the declaration that owns a setting. Avoid a second override just to make a
  conflicting definition win. Keep shared policy in one place and scope hardware
  workarounds to the affected host.
- Keep differences between the two hosts as small as possible. Put a setting in
  shared configuration unless hardware or the host's role requires otherwise.
- Preserve the boundary between declarative configuration and user-owned state.
  Check where a symlink points before editing: a generated file will be replaced
  on activation, while an out-of-store edit may affect the live session immediately.
- Keep dependency updates separate from unrelated fixes. When adding or removing
  an input, review the lockfile diff for changes to unrelated pins.

## Respect operational boundaries

- This repository is public. Keep secrets out of tracked files, examples, logs,
  commit messages and Nix store paths. Reference credentials at runtime; use
  `pass` for interactive secrets and the application's native login where applicable.
- Scope hardening to network attackers and secret leakage. Expanding the threat
  model is a separate decision. See ADR 0003 in `docs/adr/README.md`.
- Treat network exposure as an explicit policy decision. Check both the listener
  and the firewall. Grant access only on the intended interfaces; enabling a
  service alone is not a reason to expose it.
- Before changing boot, storage, remote access or synchronization, check the
  relevant runbook for deployment order and recovery steps. Account for changes
  that propagate to other machines or could cut off the current connection.

## Verify the claim

- Run `nix flake check --no-build` for Nix changes before switching. Evaluate
  all hosts even when working on just one: a shared change can break another host.
- Match further checks to the change. Inspect evaluated options for merge behavior,
  build the affected output for packaging changes, and check the running service
  for runtime claims. A successful evaluation proves neither build nor activation.
- Distinguish what was edited, evaluated, built and activated. Name the hosts
  actually tested and any remaining manual step. Committing or pushing a change
  does not deploy it.

## Preserve project history

- Use Jujutsu (`jj`). Inspect `jj status` and `jj diff` before committing;
  keep unrelated work out of the change. Use `jj commit`, then
  `jj bookmark move master --to @-`. Plain `git commit` desynchronizes the workspace.
- Check relevant ADRs before reversing a design decision. Explain any conflict
  and why the earlier trade-off no longer applies.
- Keep local plans and tickets out of public history. When tracking is requested,
  use `.scratch/<feature>/spec.md` and numbered files under `issues/` with a
  `Status:` line. Remove disposable build output and logs when the task ends.
- Keep this file limited to rules that change how an agent works. Put rationale
  in ADRs, operational steps in runbooks and module-specific caveats in the
  module README. Leave discoverable configuration details in the configuration.
