---
name: kanbai-standup
description: "Trigger: standup, what did I do yesterday, what am I working on, daily update, /kanbai-standup. Reads the last day of comments and status changes off the board and produces did / doing / blocked."
---

# Build the standup from the board

**Read-only. This skill never writes anything.** It reports what the board
already knows.

## Scope

1. `kanban_resolve_workspace` for the project.
2. `kanban_list_tasks` for it.
3. For each task that moved or was commented on recently,
   `kanban_list_task_comments`.

The window:

- **`sprints`** projects — the last 24 hours.
- **`weekly`** projects — the current ISO week, because that is the unit the
  project already reports in.

## Output

Three sections, in this order:

**Did** — tasks that reached `done` or `review` in the window, and the notes
written on them. The notes are the substance; a title alone says a row moved,
not what was learned.

**Doing** — tasks in `in_progress`. Name the branch when the task carries one.

**Blocked** — tasks in `blocked`, `needs_revalidation`, or anything sitting in
`review` longer than the window. Say what each is waiting on, and on WHOM when
the board says.

## Rules

- Say the finding, not the row. "Invitations are done but emails are stubbed"
  beats "TASK-123 moved to review".
- Nothing in a section — say so in one line. Do not pad it.
- Do not invent progress. If the board is quiet, the honest report is that the
  board is quiet.
- Do not move, comment on, or create anything while building this.
