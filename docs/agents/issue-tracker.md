# Issue tracker: Local Markdown

Issues and specs for this repo live as markdown files in `.scratch/` (gitignored; local only).

## Conventions

- One feature per directory: `.scratch/<feature-slug>/`
- The spec is `.scratch/<feature-slug>/spec.md`
- Implementation issues are one file per ticket at `.scratch/<feature-slug>/issues/<NN>-<slug>.md`, numbered from `01`, never a single combined tickets file
- Triage state is recorded as a `Status:` line near the top of each issue file (see `triage-labels.md` for the label strings)
- Comments and conversation history append to the bottom of the file under a `## Comments` heading

## Planning with Superpowers

`brainstorming` and `writing-plans` default to documents under `docs/superpowers/`. This repo's agent rules override those locations with the local `.scratch/` tracker:

- The **design and plan document** is `.scratch/<feature-slug>/spec.md` (requirements, approved design, implementation approach, risks, open questions).
- The **task list target** is `.scratch/<feature-slug>/issues/`, one file per task, with the skill's checkable steps. Keep one authoritative task list here.
- `spec.md` records that the tasks are tracked under `.scratch/<feature-slug>/issues/`, so downstream sessions know where to look.

Each task file mirrors the skill's task structure: description, acceptance criteria, exact files and interfaces, verification commands, dependencies, and checkbox steps. Link each task back to `spec.md`; executors read both. Use `verification-before-completion` before declaring success, including the checks required by `AGENTS.md`. Update `Status:` as work progresses and append findings under `## Comments`; do not rewrite history, and never bulk-close or delete another plan's open tasks.

## When a skill says "publish to the issue tracker"

Create a new file under `.scratch/<feature-slug>/` (creating the directory if needed).

## When a skill says "fetch the relevant ticket"

Read the file at the referenced path. The user will normally pass the path or the issue number directly.
