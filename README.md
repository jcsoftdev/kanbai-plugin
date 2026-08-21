# kanbai — Claude Code plugin

Automatic work tracking for [kanbai](https://kanbai.jcsoftdev.com)
boards. The branch you are on decides which task moves, and it moves
without anyone remembering to move it.

## Install

```sh
claude plugin marketplace add jcsoftdev/kanbai-plugin \
  && claude plugin install kanbai@kanbai \
  && claude plugin update kanbai@kanbai
```

The same line installs and updates. Every step is idempotent, so
there is no second command to look up later.

Then, once per repository:

```
/kanbai-init
```

That links the directory to a project and writes the credential the
hooks need. Without it every hook exits silently and nothing is
tracked.

## What you get

| | |
|---|---|
| `/kanbai-init` | Link this directory to a project and repo. Run once. |
| `/kanbai-track` | No task on this branch? Proposes tasks from the diff. |
| `/kanbai-note`  | Write down what you FOUND OUT, on the branch's task. |
| `/kanbai-standup` | did / doing / blocked, read off the board. |

Two hooks run on their own: one at session start resolves the branch
to a task and moves it out of `todo`, and one after edits advances it
as the work advances. Neither ever creates a task, writes a comment,
or moves a task backwards.

---

**This repository is generated.** Its source is `plugins/kanbai/` in
the kanbai monorepo, published by CI on every merge. Changes made
here are discarded on the next publish — open an issue instead.
