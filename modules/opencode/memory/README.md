# OpenCode memory

Home Manager installs the server plugin, `memoryctl`, a user socket and a
maintenance timer. The Python process uses SQLite and FTS5 locally, loads
the pinned quantized MiniLM on CPU, and has no TCP listener. State and
private keys live in `$XDG_STATE_HOME/opencode-memory` (usually
`~/.local/state/opencode-memory`), outside the checkout and Syncthing.

## Use

### Native sidebar and browser

Click **Memory** in the session sidebar to expand it, or use
`/memory-toggle`. The header reports the local encoder state. Click the note
count to inspect the last recall, or the conflict indicator to review competing
versions. The expanded view shows project and personal counts, last injected
UTF-8 bytes (not a tokenizer estimate), learning activity, candidates and Dream.
`ack` means the last peer receipt, not proof that the other machine is online.

| Native command | Action |
| --- | --- |
| `/memory-browse` | Browse 40 notes per page, filter by scope, find by key or text across pages |
| `/memory-save` | Create a project or personal note |
| `/memory-recall` | Inspect the last context injection and why each still-current note matched |
| `/memory-pending` | Review candidates and related evidence, approve or dismiss |
| `/memory-conflicts` | Compare proposals, keep a version or write a resolution |
| `/memory-pause` | Toggle capture and recall for this session |
| `/memory-dream` | Run consolidation and inspect the result |

These commands use the plugin RPC directly, with no model request. Select a
row to inspect it, open a local source session when available, edit, inspect
the latest 20 revision links, or forget. The source message ID is in Details;
OpenCode's router opens the session, not a specific scroll position. Foreign
session identifiers are not replicated. Changed versions and new evidence
invalidate old edit dialogs. Reopen the row to review the latest state.
The server keeps the last turn's source identifiers and match reasons in
memory for up to 64 sessions per location, not a log of prompts or notes.
Reloading clears this transient view. The sidebar refreshes every ten seconds.

### Model tool and CLI

After switching, use `/reload` and start a new session. `/memory` is a
prompt command backed by the model's `memory` tool. Examples:

```text
/memory status
/memory save build-check Run the integration tests before packaging
/memory show build-check
/memory correct build-check Run both unit and integration tests before packaging
/memory search packaging
/memory forget build-check
/memory restore build-check Run tests before packaging
/memory dream
/memory pause
/memory resume
```

Explicit saves quote a short excerpt from the current user message. The
tool defaults to this project; ask for a *global* preference to share across
projects. Use `memoryctl` for deterministic management outside the model:

```sh
memoryctl status
memoryctl list
memoryctl save reply-style 'Prefer short answers' --kind preference
memoryctl show reply-style
memoryctl forget reply-style
```

The CLI defaults to `personal`. For project operations add `--scope` with
the exact `repo:…` or `local:…` reported by the plugin. `show` includes
source host, timestamp, revision and, on the originating machine, a session
and message ID. `correct` resolves all current conflicting versions of a
key. `restore` explicitly opens a new generation after forgetting.

For a summary or handoff, explicitly bind its sources in the same scope:

```sh
memoryctl save release-check 'Run packaging tests' --kind decision
memoryctl save next-task 'Continue packaging tests' --kind handoff --depends-on release-check --target-host framework
```

Repeat `--depends-on` for multiple sources (16 including ancestors). `show`
lists source revisions and the target separately from the recording host.
Editing a summary preserves its dependencies. A changed source suspends
the summary; review and correct it with the updated `--depends-on` keys.
Forgetting a source withdraws linked notes and cancels linked candidates.
Unlinked copies cannot be identified automatically. To reuse a withdrawn
key, forget it first and explicitly restore it with new evidence.
`memoryctl rebuild` regenerates local views from the event journal.

### Check a file fragment before recall

From the project directory, bind a project fact to a specific line range:

```sh
memoryctl save schema 'Schema revision is 53' --kind fact --scope "$scope" --anchor schema.sql:8-10
memoryctl show schema --scope "$scope"
```

Set `scope` to the project ID from `/memory status`. In OpenCode, include
the literal `schema.sql:8-10` in the save request and ask to bind that range.
Paths are relative to the current session directory. Only the local database
stores the locator and SHA-256 digest. The engine checks the working copy,
including uncommitted changes, before returning a match. Changes outside
the selected lines are fine. Shifted, changed or missing lines, or a peer
without local evidence, suppress the note and linked summaries. `show`
reports `verified`, `changed`, `unavailable` or `unverified`. Review before
using `correct` with the new range. A verified range establishes that the
bytes still match, not that the original interpretation was correct.
Limits: 100 lines, 1 MiB text files. Facts without a range remain manual-only.

### What is automatic?

The plugin examines the delivered user turn on context assembly. It skips
subagents, avoids learning from forks and file attachments, and does not
mine old conversations. Direct short statements such as “我喜欢用中文回答”,
“我们决定使用本地缓存” or “Next time continue the migration” can create
project notes. This is conservative pattern matching, not a second LLM.
For guaranteed capture use an explicit save and check its result. Qualify one-off requests with “这次”
or “this time”. Pause before entering a private conversation. A pause
blocks future memory requests for this session; it cannot remove text the
model has already seen. Secret detection is best effort.

### Agent proposals

The working model can call `memory` with `action: propose` before it finishes
an eligible turn. No separate summarizer reads the transcript. A short hint
and the tool schema use context; a proposal normally adds a tool round trip.
Models may skip a lesson or choose a different topic key. Keep explicit
saves for information that must survive.

- Prefer durable preferences, corrections, rationale behind decisions and
  handoffs that can't be inferred from the repository. For troubleshooting,
  capture the failure, cause, failed alternative, fix and verification.
- The plugin supplies the project, current message and session. A proposal
  needs an exact supporting quote from that message (up to 2,400 characters
  for the turn, 400 for the quote and 400 for the resulting note). An
  experience also requires a verification summary and a reference to a
  completed inspection or shell tool in the same turn. This is a locator,
  not proof the command succeeded or that the explanation is correct.
- `/memory-pending` shows the summary, quote and source. Approve a version
  or dismiss the group. Candidates are local and excluded from automatic
  recall and replication. The model already sees its own tool inputs.
  Approval publishes only the note through the normal event path, never the
  separate quote, session ID or tool locator. Global scope still requires
  an explicit request.
- A message can supply one agent proposal. A later correction replaces its
  own session's draft. Different texts for the same key require selection;
  a competing proposal suspends an active note locally until resolution.
  Use `/memory-conflicts`. Changing keys can defeat conflict detection.
- Dream may promote matching proposals from independent sessions only when
  the full user statements match and pass the conservative filters. It saves
  the **user statement**, not a generated interpretation. Partial quotes and
  agent-generated engineering lessons need review even when repeated.

Local Dream runs daily or after a backlog of candidates; `memoryctl dream`
forces it. Short “Verified fix:” / “验证通过：” statements require matching
evidence from two different sessions. Dream drops unconfirmed candidates
after 14 days, retains unresolved disputes, promotes corroborated experiences and prunes expired search
entries. Handoffs last 7 days and experiences 30 days. Close a handoff with
`forget`. A second reply-language preference can suspend the original until
you review `show reply-language` and `correct` it. Dream never invokes a
generative model or installs a skill. Up to three clearly marked statements
in one short turn can be captured separately. Verified fixes with the same
body and different confirmation prefixes count as corroboration across
independent sessions. Dream also compares up to 32 recent experience
candidates using local MiniLM when available. Similar wording is shown
for review only; similarity alone never merges or promotes experience.

Automatic recall is limited to three notes and a byte budget. Preferences
are prioritized; handoffs require a continuation request. Other notes need
keyword coverage or semantic similarity. While MiniLM starts, lexical
search remains available. Recalled text goes to the selected model as
historical context, not as proof of current system state. `list`, `search`
and `show` also disclose results to that model when invoked through a tool.

## Pair desktop and framework

1. Deploy the same configuration on both machines. Check that `~/Documents`
   is the existing Syncthing folder and is healthy. Check `memoryctl status`
   and `systemctl --user status opencode-memory.socket opencode-memory-maintenance.timer`.
2. On **each** machine, run `memoryctl identity`. This creates private keys
   locally if absent and prints only a public age recipient plus an Ed25519
   verification key. Exchange these public lines over a trusted channel.
3. On each machine run `memoryctl pair 'OTHER_PUBLIC_LINE'` with the other
   host's complete line. Pairing is exclusive and enables replication of
   existing and future personal and remote-backed project notes. Directories
   with no recognized Git origin stay local. Check that both clones use the
   same host and repository path. Local SSH aliases need consistent names.
4. Run `memoryctl sync` on each side, or let the minute timer run. Test
   `memoryctl save sync-check 'orchid'` on one, `memoryctl show sync-check`
   on the other, then `memoryctl forget sync-check`. `unconfirmed` is the
   number of local shared events without peer receipts, not a network health
   check. A received conflict is not an adopted answer.

`~/Documents/OpenCode/memory/v1` carries signed, age-encrypted event and
receipt files. Other Documents peers (phone, TrueNAS) receive ciphertext.
Never store the private identity, signing key, database or embeddings there.
Forget writes a tombstone even when offline. The other workstation can
still recall its old state until it receives the tombstone. Older ciphertext
can be pruned by the author after peer acknowledgement. Forget does not
erase original sessions, provider history, backups or Syncthing versions.

To suspend replication stop the maintenance timer **on both workstations**
and avoid manual `sync`. Preserve the local state directories and key pairs
when restoring a machine. Check the peer identity before restarting; do
not silently replace a trusted key or undo a deletion by removing files
from Documents. Removing the plugin and user units via Nix leaves user
state intact.
