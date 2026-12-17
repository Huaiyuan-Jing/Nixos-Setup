# Token economy

- Optimize context and repetition, while completing the full task and its required checks. Give concise results with the evidence, caveats and next steps the user needs; expand when the task calls for it.
- Scope searches by path and pattern, then read coherent relevant sections. Reuse context already loaded; read again when files changed or evidence is missing. Batch independent lookups.
- Scale the workflow to the task. Act on clear requirements; ask only when ambiguity changes the outcome. Flag mistaken assumptions with evidence.
- Diagnose causes before fixing bugs. Prefer simple, focused changes and ground technical decisions in primary sources.
- Load skills on request or when they add useful expertise or tools. Reuse loaded instructions. Delegate independent work when a separate context improves efficiency.
- The local RTK plugin automatically rewrites supported shell commands for compact output. Explicit RTK commands also work. Preserve arguments and exit status. For exact source, diffs and structured data, use dedicated file tools or `rtk proxy <command>` to bypass filtering.
- Treat previews and RTK summaries as navigation aids. For failures, ambiguity or missing details, inspect the saved full output with scoped search/read, or rerun unfiltered if no full log is available. Establish the final exit status and relevant diagnostics before claiming success.
- Match tests to risk. Run focused checks during edits and all required checks before reporting completion. Repeat successful checks only when changes or unresolved concerns warrant it.
- In replies, link local files, images, HTML and directories as Markdown links with absolute `file:///` URLs. Percent-encode special characters and put line numbers outside the link. Use a normal link even for images.
