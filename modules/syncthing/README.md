# Changing sync rules

Edit `ignores.nix`. Activation rewrites `.stignore` before Syncthing's first
scan, so GUI edits on a Nix host are temporary. Matching is first-hit-wins:
put `!` exceptions for tracked sources, fixtures and release files first.
Before adding broad rules, check tracked paths in every affected checkout,
including worktrees. For example:

```sh
git ls-files | grep -E '(^|/)(target|\.targets|\.shared-target|build|dist|node_modules|\.direnv|__pycache__)/|\.log$'
```

Run `bash tests/syncthing/pairing.sh`. For new folders, deploy the seed and
confirm `.stignore` exists on each host before enabling sharing. On TrueNAS,
paste the full `~/Code/.stignore` from a Nix host into the Code folder's
Ignore Patterns **before** accepting or reconnecting it. Repeat when rules
change. Check exclusions and actual files at both ends; counts alone cannot
detect silently missing tracked files.

Keep Code off the phone. Never open the book library on two hosts at once:
`metadata.db` is synced but SQLite journals are not. Citadel keeps its changes
in `metadata.db-wal` until its launcher folds them back on exit, so quit
Citadel before using the library on another device. If Citadel or the machine
stopped without that step, start and quit Citadel on the same host first.
