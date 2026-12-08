# Syncthing

`pairing.nix` owns the folder set, per-folder device scope, GUI loopback binding, user/group/dataDir plumbing, and the declarative ignore rules.

## Folder scope

| Folder | id | Desktop | Framework | TrueNAS | Phone |
| ------ | -- | ------- | --------- | ------- | ----- |
| Documents | `default` | yes | yes | yes | yes |
| Code | `ajz7t-ucwpu` | yes | yes | yes | **no** |
| CalibreLib | `wkcpg-nj4tv` | yes | yes | yes | yes |

Code stays off the phone because it is still roughly 272k files / 8.3 GiB after ignores. Documents and CalibreLib are shared with every peer. Code is shared only with the other Hosts and the external peer with the stable Mesh key `truenas`; adding an external peer does not grant Code access. Host and external device keys must be distinct.

## Ignore rules

Source of truth for patterns: `ignores.nix`, one list of Syncthing pattern lines per folder. `pairing.nix` derives both outputs from the same folder declaration:

1. `services.syncthing.settings.folders.<name>.ignorePatterns` — the NixOS module posts the list to `/rest/db/ignores`.
2. `system.activationScripts."syncthing-ignores"` — writes `/home/hyjing/<folder>/.stignore` before the service starts.

The second path exists because `syncthing-init` adds a folder through the REST API before it posts the ignore list. Without the pre-seeded file, the first scan of a newly added folder can briefly see build output.

**Edit the repo, never the Syncthing GUI.** Activation rewrites `.stignore` on every switch (and on boot).

### Why the whitelists exist

Syncthing ignore matching is first-match-wins, so whitelists must appear before the pattern they except:

- `!/intgral/intcad/packages/assistant-web/dist` and the matching worktree path: this `dist` is git-tracked release output.
- The explicit mastra whitelists: `packages/cli/src/commands/build`, `mastracode/factory/src/build` and `packages/deployer/src/build` are tracked source, not generated output; the `find-workspaces` fixtures whitelist rescues a tracked `node_modules` fixture.
- `!/ece438_network/docs/experiments/**`: the whole subtree is tracked experiment evidence, including deep `netem/**` logs.
- `!/intgral/open-source/mastra/packages/loggers/src/file/fixtures/test.log`: a tracked fixture, not a build log.

`.shared-target` is intcad's custom CARGO_TARGET_DIR on framework and is excluded next to `target`/`.targets`.

**Audit before adding a broad rule.** A file count cannot detect silent exclusions. For every repo under `~/Code`, compare tracked paths with the generic rules:

```bash
for repo in ~/Code/* ~/Code/intgral/*; do
  [ -d "$repo/.git" ] || continue
  (cd "$repo" && git ls-files | grep -E '(^|/)(target|\.targets|\.shared-target|build|dist|node_modules|\.direnv|__pycache__)/|\.log$')
done
```

Every hit must either be an intended generated path or be added to `ignores.nix` as a `!` whitelist. Do not add a rule without running this audit.

## Deployment order

1. Land the ignore rules and the activation seed first (Code may still be absent). Switch both hosts and confirm the three `.stignore` files exist.
2. Add Code to the folder map. Switch desktop first. On TrueNAS, paste the patterns before accepting/starting the Code folder. Switch framework last (it must already have the seeded `.stignore`).
3. Verify with the REST API below before trusting the sync.

## TrueNAS

TrueNAS is not Nix-managed. For the Code folder:

1. Open the folder's **Ignore Patterns** editor in the Syncthing GUI.
2. Paste the full content of `~/Code/.stignore` from a Nix host.
3. Save, then accept/start the folder.

If the folder already existed under id `ajz7t-ucwpu`, update its patterns before reconnecting it; otherwise a stale local pattern set can re-advertise build output.

## Verification

From the repository root, `bash tests/syncthing/pairing.sh` exercises folder scope, activation seeds and identity collisions without a live sync.

On a Nix host (API key lives in `~/.config/syncthing/config.xml`):

```bash
KEY=$(awk -F'[<>]' '/<apikey>/{print $3}' ~/.config/syncthing/config.xml)
curl -s -H "X-API-Key: $KEY" "http://127.0.0.1:8384/rest/db/ignores?folder=ajz7t-ucwpu"
curl -s -H "X-API-Key: $KEY" "http://127.0.0.1:8384/rest/db/status?folder=ajz7t-ucwpu" \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print({k:d.get(k) for k in ("state","localFiles","localBytes","needBytes","ignorePatterns")})'
```

Expected for Code: a non-empty `ignore` list, `ignorePatterns: true`, and a local state roughly **260k–275k files / 8–9 GiB**. A count near 440k means the ignores are not active; a count alone cannot prove that no tracked file is silently excluded, so run the audit above as well. On TrueNAS, also check that no build directories arrived:

```bash
find /mnt/<pool>/Code -type d \( -name target -o -name .targets -o -name .shared-target -o -name .direnv \) | head
```

## Caveats

- Documents ignores Obsidian's device-local state (`workspace*.json`, appearance/plugin enablement, `.trash`) to stop conflict copies. The vault remains a git/jj repo behind a Codeberg remote.
- CalibreLib keeps `metadata.db`; SQLite journals are ignored. Never run Calibre on two hosts at once.
- Folder scope and ignore rules are only as good as the last verification: run the REST checks and the tracked-file audit above on every device after a change. There is no eval-time assertion layer (ADR 0019).
- The old synced `~/Code/.stglobalignore` (from the previous `#include` scheme) is obsolete; remove it if it is still present so nobody resurrects contradicting rules. `.stignore` is fully generated from `ignores.nix`.
