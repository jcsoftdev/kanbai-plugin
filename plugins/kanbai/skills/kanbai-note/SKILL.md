---
name: kanbai-note
description: "Trigger: take a note, note this for standup, write this down on the task, /kanbai-note. Writes what we FOUND OUT while working as a comment on the branch's task — not what the diff already says."
---

# Write down what we found out

Invoked, never automatic.

The most valuable thing a session produces for tomorrow's standup is rarely in
the diff. It is the thing we discovered. **The commit carries what changed;
this carries what we learned.**

## What goes in

The finding. Something a teammate could not read off the code:

- A thing that turned out not to work the way everyone assumed.
- A dependency, a missing config, a blocker.
- A decision and the reason for it.
- Something now known to be true that nobody had written down.

## Voice

- First person, plain sentences, the way you would say it out loud.
- **Lead with the finding, not the file.**
- Technical detail only when the finding cannot be stated without it.
- Short. One paragraph, occasionally two.

**Good:**

> The invitation endpoint is done. Emails are stubbed — there is no provider
> configured yet, so nothing actually leaves the server.

**Bad:**

> Implemented `POST /projects/:id/invitations` with
> `InvitationsService.create`, added DTO validation and 3 e2e specs.

That second one is the diff. It is already in git, and nobody says it at
standup.

## Where it goes

1. Read `session.json` under `$(git rev-parse --git-dir)/kanbai/` for the task
   the current branch resolves to. If it is missing, call
   `kanban_find_task_by_branch` with the `repo_id` from
   `kanban_resolve_workspace` and the current branch.
2. `kanban_create_task_comment` on that task.

**With no task bound, ask which one.** Do not guess, and do not create a task
to hang the note on — offer `/kanbai-track` if the work genuinely has no task
yet.

If the lookup returns more than one task, show both and ask. A feature split
across two rows is exactly when a note lands on the wrong one.

## Before writing

Show the human the note and let them correct it. It goes on a board other
people read.
