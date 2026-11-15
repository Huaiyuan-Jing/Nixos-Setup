# Triage Labels

Triage state is recorded as a `Status:` line in each issue file (see `issue-tracker.md`). These are the canonical label strings shared by the tracker and any human-facing triage.

| Label              | Meaning                                        |
| ------------------ | ---------------------------------------------- |
| `needs-triage`     | Maintainer needs to evaluate this issue        |
| `needs-info`       | Waiting on reporter for more information       |
| `ready-for-agent`  | Fully specified, ready for an agent to pick up |
| `ready-for-human`  | Requires human implementation                  |
| `done`             | Implemented and verified                       |
| `wontfix`          | Will not be actioned                           |

When a skill or workflow refers to a triage state, use the corresponding label string from this table. Edit the table to match whatever vocabulary you actually use; do not delete labels elsewhere without a deliberate decision.
