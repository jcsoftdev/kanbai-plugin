---
name: kanbai-init
description: "Trigger: link this repo to kanbai, set up kanbai tracking, kanbai says the directory is unbound, /kanbai-init. Binds the current directory to a kanbai project and repo, and writes the credential the tracking hooks need. Run once per repository per machine; safe to re-run."
---

# Link this directory to a kanbai board

Two things have to be true before automatic tracking works, and this skill is
where both get done: the directory must resolve to a **repo**, and the hooks
must have a **credential** of their own.

Idempotent by design. Re-running it on a bound directory reports and stops.

## 1. Is it already bound?

Call `kanban_resolve_workspace` with the absolute path of the current
directory.

**If it resolves**, report the project, the repo slug and the tracking mode,
then go to step 3 — the binding half is done.

**If it 404s**, the directory has never been linked. Continue.

## 2. Bind it

1. `kanban_list_projects`. Show the human what they can pick from.
   - Do NOT create a project. `kanban_create_project` mints a whole tenant and
     is never the right answer to "this folder is not linked yet".
2. Ask which project this directory belongs to. Wait for the answer.
3. `kanban_list_repos` for that project.
4. Pick or create the repo:
   - If one of them is obviously this repository, use it.
   - Otherwise `kanban_create_repo`. Take the **slug** from the directory
     basename and `remote_url` from `git remote get-url origin`. A repo with no
     remote is fine — `remote_url` is a hint used to auto-bind a fresh
     checkout, never the identity.
5. `kanban_link_workspace` with the absolute path and the project id.

A path binds to a **repo**, not to a project — migration 013 dropped
`project_id` from `project_workspaces` — so the project is always
`repo.project_id`. Never store a project separately from its repo; they can
only disagree.

## 3. The hooks need their own credential

**This is the step people skip, and skipping it means the tracking silently
never runs.**

The hooks are shell scripts. They are not the MCP client, they do not share its
process, and they cannot borrow its credential. Check, in this order:

- **The session-start line did not say tracking is off** — a credential is
  already in place. Say so and stop.
- **`~/.kanbai/credentials` has a `KANBAN_API_KEY`**, or **`KANBAN_API_KEY` is
  set in the environment** — done. Say so and stop.
- **None of those** — there is nothing to copy: on the OAuth lane the token
  lives inside the MCP client and never reaches the shell. Tell the human to
  mint an API key in the kanbai web UI with the `task:read` and `task:write`
  scopes, then run `/plugin configure kanbai` and put it in the **kanbai API
  key** field. Claude Code keeps it in its credential store. One deliberate
  step, once per machine.

Do NOT ask them to paste the key into the conversation: it would stay in the
transcript. If they cannot use the plugin's own field, they can create
`~/.kanbai/credentials` themselves, with mode `600`:

```sh
KANBAN_API_URL=https://api.kanbai.jcsoftdev.com/api
KANBAN_API_KEY=<the key>
```

Never print the key.

## 4. Report the tracking mode

Say which mode the project is in and what it means:

- **`sprints`** — tasks belong to sprints somebody plans.
- **`weekly`** — tasks land in the current ISO week automatically.

If the human wanted `weekly` and the project is on `sprints` (or the reverse),
send them to the **web UI**. `tracking_mode` is deliberately not reachable over
MCP — `kanban_update_project` rejects it — so do not try, and do not suggest a
workaround.
