# Changelog

All notable changes to the kanbai Claude Code plugin are documented here.
Format loosely follows [Keep a Changelog](https://keepachangelog.com/) —
newest entry first, one heading per published version. publish-plugin.yml
checks that this file's top entry matches `.claude-plugin/plugin.json`'s
`version` before publishing (F-ver-1), so a version bump with no changelog
entry — or a changelog entry with no version bump — fails CI instead of
reaching the public mirror silently.

## [1.1.0] - 2026-12-26

- The plugin now brings the kanbai MCP server with it, so the skills work
  without a separate `claude mcp add`.
- New `api_key` option: Claude Code asks for the key and stores it, so it no
  longer has to be pasted into the conversation. `KANBAN_API_KEY` and
  `~/.kanbai/credentials` keep working.
- Fixed: a directory with a space in its path was reported as not linked.
- Each hook is declared once, in `hooks/hooks.json`.
- Added a README, an icon and the listing details for the Claude directory.
- The plugin is now under the MIT license. The kanbai service is not.

## [1.0.0] - 2026-08-21

Initial public release.

- `/kanbai-init` — link a repository to a kanbai project and repo, and
  write the credential the hooks need.
- `/kanbai-track` — propose tasks from the current branch's diff when none
  is linked yet.
- `/kanbai-note` — record a finding as a comment on the branch's task.
- `/kanbai-standup` — did / doing / blocked, read off the board.
- `SessionStart` hook resolves the current branch to a task and moves it
  out of `todo`.
- `PostToolUse` hook (on `Edit`/`Write`) advances the branch's task as work
  progresses. Neither hook ever creates a task, writes a comment, or moves
  a task backwards.
