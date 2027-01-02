# Design decisions

Original ADR numbers are retained for references in scripts and history.
Use `jj file show -r cac21e8e docs/adr/<filename>` for the full historical record.

## Security and identity

- **0002 — Public history.** The original repository exposed credentials.
  Rotate first; changing history cannot revoke a secret. Old local clones
  may retain the original history. Never use them as mirrors for publication.
- **0003 — Threat model.** Address network attacks and credential leakage.
  Treat the tailnet as semi-trusted: restrict each service separately. A
  general lockdown against malicious local code is outside this policy.
- **0004 — Mesh.** A machine becomes a host when registered in the mesh.
  Derive the flake and peer lists from the same identities. External devices
  participate in sync without becoming hosts; folder access is a separate choice.
- **0006 — School VPN.** Use NetworkManager for split routes and DNS. Niri lacks
  the OpenConnect sign-in dialog, so `scripts/vpn-up.sh` handles interactive
  login and `scripts/vpn-down.sh` clears session data. Keep the connection
  local: modifying a declarative profile can leave duplicates after reboot.
- **0021 — Updates.** Anonymous HTTPS fetches and the `gh` credential helper
  avoid security-key prompts halfway through unattended rebuilds. Authorize
  sudo in the caller's terminal, outside `script`'s new PTY. Keep Git's SHA-1
  format while Nix's libgit2 requires it. A `path:` flake can copy ignored
  files to the public Nix store.

## Maintenance

- **0018 — Kernel** (replaces 0001 and 0017). Use the published CachyOS
  derivations unchanged for cache hits. Zen 4 is host-specific; generic is
  the portable default. Keep mitigations and signed boot. **0005** rejected
  native userspace rebuilds: the compression benchmark showed no useful gain.
- **0015 — Onboarding.** Keep rare, machine-dependent steps in runbooks.
  Automate repeatable checks rather than irreversible setup.
- **0016 — Shell.** Home Manager owns Zsh completion and the prompt. Use
  editable abbreviations for Fish-style shortcuts and individual plugins
  rather than a second shell framework.
- **0019 — Verification.** Test behavior, not copies of configuration literals.
  `nix flake check --no-build` evaluates hosts but does not run build-time
  probes. Use targeted tests or run the relevant program.

## Applications

- **0008 — OpenCode** (replaces 0007). Keep one default agent with native
  per-host login and model selection. Avoid a second routing proxy.
- **0009–0014 — Retired inference deployments.** Old Ollama and Ternary
  service instructions are obsolete. Desktop's [LocalLLM](../runbooks/desktop-gpu.md)
  is a separate loopback-only service, independent of OpenCode.
- **0020 — Horizon.** Remove unused flake inputs along with the launcher;
  downloaded games and user-created entries remain local.
- **0022 — Book library.** Citadel replaces Calibre and edits the same library
  format; Foliate reads the books. Citadel leaves committed changes in
  `metadata.db-wal` after it quits, and Syncthing must not carry SQLite
  journals, so its launcher restores a rollback-journal database on exit.
  Upstream publishes no flake and no release file with a stable URL, so the
  `citadel-nix` flake repackages each stable release and routine updates
  pick it up. Run Calibre from `nix shell` for the rare conversion.
- **0023 — OpenCode memory.** Remove the cross-session memory plugin along with
  its engine and timer. Each host's `~/.local/state/opencode-memory` and the
  encrypted files in `~/Documents/OpenCode` remain. Syncthing carries the
  latter, so deleting them on one host also deletes them on the others.
- **0024 — Pi alongside OpenCode.** Install Pi without changing OpenCode, which
  stays the default under 0008 until Pi has passed real Orca dispatches. Both
  agents share the OpenDesign coverage check, the workspace ID file, the
  instruction files and the skill list; those stay under `modules/opencode`
  for now. Only Pi's model discovery is new, because a hand-written list would
  go stale. Removing OpenCode is a separate decision. It would move the shared
  files out of `modules/opencode` and change the Orca dispatch check, which
  still reads quotas from the OpenCode service.
