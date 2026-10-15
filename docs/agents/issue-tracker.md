# Issue tracker: Local Markdown

Issues and specs for this repo live as markdown files in `.scratch/` (gitignored; local only).

## Conventions

- One feature per directory: `.scratch/<feature-slug>/`
- The spec is `.scratch/<feature-slug>/spec.md`
- Implementation issues are one file per ticket at `.scratch/<feature-slug>/issues/<NN>-<slug>.md`, numbered from `01`, never a single combined tickets file
- Triage state is recorded as a `Status:` line near the top of each issue file (see `triage-labels.md` for the label strings)
- Comments and conversation history append to the bottom of the file under a `## Comments` heading

## Planning with the agent-skills pack

`planning-and-task-breakdown` defaults to `tasks/plan.md` + `tasks/todo.md`. This repo's agent rules designate the `.scratch/` tracker instead, so:

- The **plan document** is `.scratch/<feature-slug>/spec.md` (design decisions, risks, open questions).
- The **task list target** is `.scratch/<feature-slug>/issues/`, one file per task — not `tasks/todo.md`. Do not maintain a parallel `tasks/` checklist.
- `spec.md` records that the tasks are tracked under `.scratch/<feature-slug>/issues/`, so downstream sessions know where to look.

Each task file mirrors the skill's task structure: description, acceptance criteria (what "done" means for that task, distinct from the project-wide Definition of Done), verification steps, dependencies, files likely touched, and estimated scope. Update `Status:` as work progresses and append findings under `## Comments`; do not rewrite history, and never bulk-close or delete another plan's open tasks.

## When a skill says "publish to the issue tracker"

Create a new file under `.scratch/<feature-slug>/` (creating the directory if needed).

## When a skill says "fetch the relevant ticket"

Read the file at the referenced path. The user will normally pass the path or the issue number directly.
