# OpenCode memory

After switching, run `/reload`. Use **`/memory`** to browse, search, edit or
forget notes, or toggle automatic capture and recall for this project on this
device. The native dialog does not call a model. The toggle survives restarts;
manual access remains available. To pause just one session say “这个会话别用记忆”
or “don't use memory”. Pausing cannot retract context already sent.

## What gets remembered

The working model can save a project note from the current user turn without
approval. It should skip guesses, examples, one-offs and facts recoverable
from code. Explicit reply-language preferences also have a deterministic
fast path. No background LLM scans transcripts. Automatic capture is best
effort: for important notes ask explicitly, e.g. “Remember release-format:
Use NOVA: for release titles”. Ask for *global* scope to share across projects.

For corrections the model reuses the topic and quotes its previous text.
It can preserve exceptions in the revised statement. Similar notes prompt
the model to compare before adding; similarity alone never overwrites data.
Concurrent edits on different devices suspend conflicting versions instead
of picking a winner by clock. The dialog can resolve them. Old local drafts
are not published or injected. Handoffs expire in 7 days, experiences in 30.

SQLite, FTS5, quantized multilingual MiniLM and keys stay in
`$XDG_STATE_HOME/opencode-memory` (normally `~/.local/state/opencode-memory`).
The engine listens on a private Unix socket. It injects at most three notes
within a byte budget, preferring task matches over unrelated defaults. Injected
notes and model tool results are visible to the selected provider. Avoid
secrets; detection is best effort.

## Local operations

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
