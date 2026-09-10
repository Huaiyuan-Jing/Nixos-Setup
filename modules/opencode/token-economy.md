# Token economy

- Optimize context and repetition, while completing the full task and its required checks. Give concise results with the evidence, caveats and next steps the user needs; expand when the task calls for it.
- Scope searches by path and pattern, then read coherent relevant sections. Reuse context already loaded; read again when files changed or evidence is missing. Batch independent lookups.
- Load skills when their described workflow applies; reuse loaded instructions. Delegate when independent work benefits from a separate context, with a bounded question and concise result.
- Use the installed RTK CLI explicitly when a command summary is sufficient (e.g. `rtk git status`, `rtk test <test command>`). Preserve arguments and exit status; use native commands if unsupported. Read source, diffs and structured data unfiltered.
- Treat previews and RTK summaries as navigation aids. For failures, ambiguity or missing details, inspect the saved full output with scoped search/read, or rerun unfiltered if no full log is available. Establish the final exit status and relevant diagnostics before claiming success.
- Run focused checks during edits and all required checks before completion. Repeat successful checks when subsequent changes or unresolved concerns warrant it.
