---
status: accepted
---

# Public repository recreated without commit history

The repo's public Codeberg history contained live credentials (Posteo and Gmail app passwords, two PGP private keys, an OAuth client ID) from its earliest commits. Deleting the files from HEAD never removes them from history, and the remote was public, so anyone who browsed the repository could recover them. We recreated the remote from a fresh single-commit history instead of rewriting the old one.

Considered options: `git filter-repo` + force-push (keeps the commit graph, but any pre-existing clone still holds the secrets, and the rewrite is fiddly across two machines); leaving the history intact and relying on credential rotation alone (the secrets would remain publicly readable forever, and future contributors would keep tripping over them). We deleted the Codeberg repository and pushed a new single-root history built with `jj new root`, while keeping the local clones' full history.

Consequences: the public surface is clean from the first new commit, and credential rotation (not history surgery) is the actual defense — anyone with an old clone still has the old material. The public repo loses its evolution history; archaeology happens in local clones. Any future secret leak can be treated the same way: rotate first, then recreate the public surface.

The human-only steps (deleting the remote, pushing the fresh history) are carried by the security wizard in `scripts/security-wizard.sh`.
