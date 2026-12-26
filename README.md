# kanbai — Claude Code plugin

Automatic work tracking for [kanbai](https://kanbai.jcsoftdev.com) boards. The
git branch you are on decides which task moves, and it moves without anyone
remembering to move it. You need a free kanbai account; the plugin does nothing
useful without one.

## Install

```sh
claude plugin marketplace add jcsoftdev/kanbai-plugin \
  && claude plugin install kanbai@kanbai \
  && claude plugin update kanbai@kanbai
```

The same line installs and updates.

## Set up

1. Run `/mcp`, choose **kanbai** and sign in. This connects the board's tools.
2. Create an API key on the API Keys page of the
   [kanbai web app](https://app.kanbai.jcsoftdev.com) with the `task:read` and
   `task:write` scopes. Run `/plugin configure kanbai` and paste it there, never
   into the conversation. This is what the hooks use; without it they stay off.
3. Run `/kanbai-init` once per repository to link the directory to a project.

## What you get

| Skill | What it does |
|---|---|
| `/kanbai-init` | Links this directory to a project and repo. Run once. |
| `/kanbai-track` | No task on this branch? Proposes tasks from the diff, and creates them only after you approve. |
| `/kanbai-note` | Writes down what you found out, as a comment on the branch's task. Shows it to you first. |
| `/kanbai-standup` | Did, doing and blocked, read off the board. Never writes. |

### Try it

- "Link this repo to kanbai."
- "Nothing is tracking this branch. Propose the tasks for what I built."
- "Note this for standup: the invitation emails are stubbed, nothing is sent yet."
- "What did I do yesterday? Build my standup."

## What runs on its own, and what it sends

Two hooks, both shell scripts you can read in `hooks/`. Neither creates a task,
writes a comment or moves a task backwards, and neither sends file contents,
diffs, prompts or conversation text.

| When | What it does | What it sends |
|---|---|---|
| A session starts | Finds the task linked to the current branch and moves it out of `todo` | The directory's full path, the branch name, the word `session_start` |
| After Claude edits or writes a file | Moves a task still in `todo`. Otherwise, at most once every five minutes, checks whether the branch's pull request is open or merged | The directory's full path, the branch name, one of `edit`, `pr_open`, `pr_merged` |

- **Where it goes:** only to `https://api.kanbai.jcsoftdev.com`, with your
  kanbai API key. Set `KANBAN_API_URL` to use another kanbai server.
- **Where the key comes from:** the `KANBAN_API_KEY` variable if you set it,
  then the plugin's own option, then `~/.kanbai/credentials`.
- **Pull requests:** if the GitHub CLI is installed, the second hook runs
  `gh pr view` under your existing GitHub sign-in. It is read-only, and only
  the open or merged result is reported to kanbai.
- **What it writes locally:** `kanbai/session.json` inside the repository's git
  directory, which git never commits.

The skills use the kanbai MCP server at the same address. What they send is what
you approve: task titles, descriptions, notes, and the repository's name and
remote URL when you link it.

## Turn it off

Disable the plugin with `/plugin`, or revoke the API key in the kanbai web app.

## Help and privacy

Report a problem in the
[issues](https://github.com/jcsoftdev/kanbai-plugin/issues). The
[privacy policy](https://kanbai.jcsoftdev.com/privacy) covers what kanbai stores
and how to delete it.

---

This repository is generated from the kanbai monorepo. Changes made here are
replaced by the next release, so open an issue instead of a pull request.
