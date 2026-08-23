# 04: Commit and roll out to both hosts

**What to build:** the single shared fastfetch config change lands cleanly in version control and reaches every host. The one-file change is split into three logical commits (one per feature line), the bookmark is moved to master, and both hosts switch to the new config and verify the banner live. The ThinkPad verification is the only place the xfs birth-time path can be exercised.

**Blocked by:** 01 (Kernel version on the OS line), 02 (Public IP and location line), 03 (OS life (install age) line).

**Status:** ready-for-agent

- [x] Three logical commits exist (kernel-version line, public-ip line, os-life line), committed with `jj` per repo convention, and the bookmark sits on the new head.
- [x] Desktop switched to the new config; banner verified live on desktop against the acceptance criteria of tickets 01-03.
- [ ] ThinkPad switched to the new config; banner verified live on ThinkPad, including the xfs birth-time path for the OS life line.
- [x] No secrets or machine-specific values leaked into the shared config.

## Answer (partial — ThinkPad rollout outstanding)

Three jj commits created (kernel-version, public-ip, os-life) plus a docs commit (spec + tickets); bookmark `master` moved to the new head. Desktop switch completed and banner verified live against tickets 01-03. ThinkPad was unreachable over the tailnet at rollout time; remaining step is on the ThinkPad: pull the new commits, move the bookmark, `nixos-rebuild switch --flake .#thinkpad`, then verify the banner (especially the xfs birth-time path).
