# OpenCode memory

After switching, run `/reload`. Use **`/memory`** to browse, search, edit or
forget notes, or toggle automatic capture and recall for this project on this
device. The native dialog does not call a model. The toggle survives restarts;
manual access remains available. To pause just one session say “这个会话别用记忆”
or “don't use memory”. Pausing cannot retract context already sent.

## What gets remembered

The working model can learn clearly general preferences (such as reply language)
as **Personal** from the current user turn. Other automatic notes default to
**Project**. Host-specific notes, file evidence and dependencies cannot be
learned globally. The model should skip guesses, examples, one-offs and facts
recoverable from code. No background LLM scans transcripts. Capture is best
effort; for important notes ask explicitly, e.g. “Remember release-format:
Use NOVA: for release titles”. Say *global* for an explicit Personal save.

Current instructions win. For the same topic key, an applicable project note
overrides Personal before ranking. A project conflict blocks fallback.
Manual search stays within the selected scope. Use the same key for exceptions.

In `/memory`, choose **Promote to Personal** to move an active project
preference or decision to all projects, preserving its type and text.
Host-specific, anchored or dependent
notes are ineligible. An existing Personal entry (including a forgotten one)
blocks the move. The project copy is forgotten; use `restore` for a later exception.

**Personal · inferred** entries are defaults computed at read time. Three
distinct Git origins must agree on an active, unconditional `preference`
with matching key and exact `key=value` text. Supported values:

| Key | Values |
| --- | --- |
| `reply-language` | `zh-CN`, `zh-TW`, `en`, `ja`, `ko` |
| `response-detail` | `concise`, `balanced`, `detailed` |
| `shell-preference` | `zsh`, `bash`, `fish`, `pwsh` |
| `vcs-tool` | `git`, `jj` |

Use `decision` for project requirements. Free text never votes. Two qualifying
values cancel each other. No source text or paths are injected across projects.
Dropping below three sources withdraws the default. Editing it pins a Personal
preference; forgetting it suppresses inference for that key on both paired
devices after sync. Project sources stay intact. Use explicit `restore` to set
a new Personal value. `status` counts stored items only.

For corrections the model reuses the topic and quotes its previous text.
It can preserve exceptions in the revised statement. Similar notes prompt
the model to compare before adding; similarity alone never overwrites data.
Concurrent edits on different devices suspend conflicting versions instead
of picking a winner by clock. The dialog can resolve them. Old local drafts
are not published or injected. Handoffs expire in 7 days, experiences in 30.

SQLite, quantized multilingual MiniLM and keys stay in
`$XDG_STATE_HOME/opencode-memory` (normally `~/.local/state/opencode-memory`).
The engine listens on a private Unix socket. It injects at most three notes
within a byte budget, preferring task matches over unrelated defaults. Injected
notes and model tool results are visible to the selected provider. Avoid
secrets; detection is best effort.

## Local operations

On upgrade the engine drops the redundant FTS5 index; lexical matching uses
the same eligible notes as semantic search. Switch the engine and maintenance
job together per host. If rolling back, run `memoryctl rebuild` under the old
generation to populate its search index. No re-pairing is necessary.

`memoryctl status` reports engine and receipt state. The CLI defaults to
personal scope; use `--scope` with the exact project ID from the memory
tool's status response. `show` includes revision and local provenance.

```sh
memoryctl save release-format 'Use NOVA: for release titles' --scope "$scope"
memoryctl show release-format --scope "$scope"
memoryctl save plan 'Continue release work' --scope "$scope" --kind handoff --depends-on release-format
memoryctl save schema 'Schema v53' --scope "$scope" --kind fact --anchor schema.sql:8-10
```

Run anchored commands in the checkout. Only matching file fragments are
recalled; edit via `memoryctl correct` with a fresh `--anchor`. Unanchored
facts are manual-only. Changed sources suspend dependent notes. Forgetting
withdraws linked summaries; unlinked copies cannot be identified automatically.
Reuse a forgotten key only with explicit `restore`. `memoryctl rebuild`
reconstructs local views from the event journal.

## Pair desktop and framework

1. Deploy both hosts. Verify `~/Documents` is the existing healthy Syncthing
   folder and check `systemctl --user status opencode-memory.socket
   opencode-memory-maintenance.timer`.
2. Run `memoryctl identity` on each host. Exchange **public lines only**
   over a trusted channel. Run `memoryctl pair 'OTHER_PUBLIC_LINE'` on each.
   Pairing is exclusive and includes existing personal and remote-backed
   project events. Clones need matching origin host and path. Other folders
   stay local.
3. Run `memoryctl sync` on both sides or let the minute timer run. Save a
   test note, verify with `memoryctl show` on the peer, then forget it.
   `unconfirmed` counts shared events awaiting receipts, not online peers.

Only signed, age-encrypted events and receipts travel via
`~/Documents/OpenCode/memory/v1`. A disconnected peer can still recall old
data until the tombstone arrives. Forget does not erase sessions, backups,
provider history or Syncthing versions. To suspend sync stop the timer on
both hosts and avoid manual sync. Preserve state and private keys during
recovery; verify the peer before restarting. Do not delete transport files
to undo edits. Removing the module leaves user state intact.
