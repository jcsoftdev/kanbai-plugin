---
name: kanbai-track
description: "Trigger: no task is linked to this branch, track this work in kanbai, create tasks for what I built, /kanbai-track. Reads the branch's diff, proposes the tasks it represents, and links them to the branch once the human approves."
---

# Turn this branch into tasks on the board

The fallback for work the hooks could not resolve: nobody linked a task to this
branch, so nothing is tracking it.

**This skill never creates a task without a human saying yes.** A wrong status
is one call to fix; a board polluted with invented tasks is not.

## 1. Find the base

```sh
base=$(git symbolic-ref --quiet refs/remotes/origin/HEAD | sed 's|^refs/remotes/origin/||')
base="${base:-main}"
merge_base=$(git merge-base HEAD "origin/$base")
```

The branch was cut from somewhere. Diffing against anything else describes
other people's work as if it were this session's.

## 2. Read the shape before the content

```sh
git diff --stat "$merge_base"...HEAD
git log --oneline "$merge_base"..HEAD
```

Start here, always. A three-week branch's full diff is larger than the context
it is meant to inform. Pull the full diff only for the files that actually
decide what the work was.

## 3. Propose deliverable units, not files

Group the changes by **what was delivered**, not by what was touched. A
migration, a service, a controller and its tests are usually ONE task — nobody
puts "added a DTO" on a board.

- One feature is usually more than one task.
- Work on `main` is usually one.

Propose N tasks with a title and a description each, and say why you split them
that way. Then **stop and wait**. The human approves, edits, or merges your
split — that judgement is theirs.

## 4. Create and link

For each approved task:

1. `kanban_create_human_task`.
   - In a **`weekly`** project pass **no `sprint_id`**. The server places it in
     the current ISO week on the first write; naming a sprint yourself fights
     that.
   - In a `sprints` project, ask which sprint if it is not obvious.
2. `kanban_link_task_branch` with the task id, the `repo_id` from
   `kanban_resolve_workspace`, and the current branch.

Linking is what makes the next session's hooks find this work. A task created
and not linked is a task the tracking will miss.

## 5. Do not advance them yourself

Creating the task is where this skill stops. The hooks move status from here,
and calling `kanban_update_task_status` by hand would duplicate a rule that
lives on the server.
