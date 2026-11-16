# Syncthing

`pairing.nix` owns the folder set, per-folder device scope, GUI loopback binding, user/group/dataDir plumbing, and the declarative ignore rules.

## Folder scope

| Folder | id | Desktop | Framework | TrueNAS | Phone |
| ------ | -- | ------- | --------- | ------- | ----- |
| Documents | `default` | yes | yes | yes | yes |
| Code | `ajz7t-ucwpu` | yes | yes | yes | **no** |
| CalibreLib | `wkcpg-nj4tv` | yes | yes | yes | yes |

Code stays off the phone because it is still roughly 272k files / 8.3 GiB after ignores; Documents and CalibreLib keep every mesh device.

## Ignore rules

Source of truth: `ignores.nix`, one list of Syncthing pattern lines per folder. `pairing.nix` applies each list twice:

1. `services.syncthing.settings.folders.<name>.ignorePatterns` — the NixOS module posts the list to `/rest/db/ignores`.
2. `system.activationScripts."syncthing-ignores"` — writes `/home/hyjing/<folder>/.stignore` before the service starts.

The second path exists because `syncthing-init` adds a folder through the REST API before it posts the ignore list. Without the pre-seeded file, the first scan of a newly added folder can briefly see build output.

**Edit the repo, never the Syncthing GUI.** Activation rewrites `.stignore` on every switch (and on boot).

### Why the whitelists exist

Syncthing ignore matching is first-match-wins, so whitelists must appear before the pattern they except:

- `!/intgral/intcad/packages/assistant-web/dist` and the matching worktree path: this `dist` is git-tracked release output.
- `!/intgral/open-source/mastra/**/src/**/build` equivalents: mastra has source directories literally named `build`.
- ece438 experiment logs and the mastra logger fixture log are tracked documentation, not build output.

Re-check these with `git ls-files` before adding a broad `build`, `dist` or `*.log` rule. The generic `build` pattern is safe today only because the mastra source directories are whitelisted. `.shared-target` is intcad's custom CARGO_TARGET_DIR on framework and is excluded next to `target`/`.targets`.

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

On a Nix host (API key lives in `~/.config/syncthing/config.xml`):

```bash
KEY=$(awk -F'[<>]' '/<apikey>/{print $3}' ~/.config/syncthing/config.xml)
curl -s -H "X-API-Key: $KEY" "http://127.0.0.1:8384/rest/db/ignores?folder=ajz7t-ucwpu"
curl -s -H "X-API-Key: $KEY" "http://127.0.0.1:8384/rest/db/status?folder=ajz7t-ucwpu" \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print({k:d.get(k) for k in ("state","localFiles","localBytes","needBytes","ignorePatterns")})'
```

Expected for Code: a non-empty `ignore` list, `ignorePatterns: true`, and a local state near **272k files / 8.3 GiB**. A count near 440k means the ignores are not active. On TrueNAS, also check that no build directories arrived:

```bash
find /mnt/<pool>/Code -type d \( -name target -o -name .targets -o -name .direnv \) | head
```

## Caveats

- Documents ignores Obsidian's device-local state (`workspace*.json`, appearance/plugin enablement, `.trash`) to stop conflict copies. The vault remains a git/jj repo behind a Codeberg remote.
- CalibreLib keeps `metadata.db`; SQLite journals are ignored. Never run Calibre on two hosts at once.
- Folder scope and ignore rules are only as good as the last verification: run the REST checks above on every device after a change. There is no eval-time assertion layer (ADR 0019).
