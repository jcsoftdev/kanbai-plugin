#!/usr/bin/env bash
# Author: jcsoftdev
#
# PostToolUse on Edit|Write. This runs after EVERY file the session writes, so
# the whole design of it is about not doing work.
#
# In the common case it reads one small local file and exits. It makes a network
# call only when a task is still `todo` (a session that started before the first
# edit), and it checks the PR at most once every five minutes. Nothing here ever
# blocks on the network without a timeout.
set -uo pipefail
# shellcheck source=./kanbai-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/kanbai-lib.sh"

session=$(kanbai_read_session) || exit 0

branch=$(kanbai_json_field "$session" branch)
status=$(kanbai_json_field "$session" status)
task_id=$(kanbai_json_field "$session" task_id)
project=$(kanbai_json_field "$session" project)
repo_slug=$(kanbai_json_field "$session" repo_slug)
pr_checked_at=$(kanbai_json_number "$session" pr_checked_at)
pr_checked_at="${pr_checked_at:-0}"

# No task on this branch. SessionStart already said so once; saying it again per
# keystroke is exactly the behaviour this plugin exists to avoid.
[ -n "$task_id" ] || exit 0

# The session file can outlive the branch it describes — `git switch` does not
# notify a hook. A stale branch means the cached answer is about work this
# session is no longer doing, so stop rather than advance the wrong task. The
# next SessionStart rebuilds it.
current=$(kanbai_branch) || exit 0
[ "$current" = "$branch" ] || exit 0

kanbai_load_credentials || exit 0

resolve_ids() {
  local workspace
  workspace=$(kanbai_api GET "/projects/workspace/resolve?path=$(pwd)") || return 1
  project_id=$(kanbai_json_field "$workspace" project_id)
  repo_id=$(kanbai_json_field "$workspace" repo_id)
  [ -n "$project_id" ] && [ -n "$repo_id" ]
}

rewrite_session() {
  printf '{"branch":"%s","status":"%s","task_id":"%s","project":"%s","repo_slug":"%s","pr_checked_at":%s}' \
    "$(kanbai_json_escape "$branch")" "$1" "$task_id" \
    "$(kanbai_json_escape "$project")" "$(kanbai_json_escape "$repo_slug")" "$2" \
    | kanbai_write_session
}

# --- The edit signal ----------------------------------------------------------
#
# ONLY a task still at `todo` has anything an edit can signal. Anything at
# in_progress or beyond — or off the automatic lane entirely — means this hook
# has no work, which is the overwhelming majority of the edits in a session.
# Rewriting the session file on success is what makes the next edit free again.
if [ "$status" = "todo" ]; then
  payload=$(printf '{"branch":"%s","signal":"edit"}' "$(kanbai_json_escape "$branch")")
  if resolve_ids; then
    result=$(kanbai_api POST "/projects/${project_id}/repos/${repo_id}/advance" "$payload") || result=''
    if [ -n "$result" ]; then
      new=$(kanbai_json_field "$result" to)
      [ -n "$new" ] || new=$(kanbai_json_field "$result" status)
      [ -n "$new" ] && rewrite_session "$new" "$pr_checked_at"
    fi
  fi
  exit 0
fi

# --- The PR signals -----------------------------------------------------------
#
# These need `gh pr view` — a subprocess plus a round trip to GitHub — so they
# emphatically do NOT ride on every edit. Five minutes is not tuned; it is
# chosen to be obviously cheap. A PR that opened thirty seconds ago showing up
# on the board four minutes late costs nobody anything.
now=$(date +%s)
[ $(( now - pr_checked_at )) -ge 300 ] || exit 0

# Stamp BEFORE the check, not after. Stamping after means a slow or failing
# check leaves the clock untouched and every subsequent edit retries it — the
# exact per-keystroke network call the rate limit exists to prevent.
rewrite_session "$status" "$now"

signal=''
if command -v gh >/dev/null 2>&1; then
  pr=$(kanbai_run_bounded 3 gh pr view --json state,mergedAt 2>/dev/null) || pr=''
  if printf '%s' "$pr" | grep -q '"state":"MERGED"'; then
    signal='pr_merged'
  elif printf '%s' "$pr" | grep -q '"state":"OPEN"'; then
    signal='pr_open'
  fi
else
  # No `gh`. The branch having landed on its base is the one PR-shaped fact git
  # alone can answer: if HEAD is already an ancestor of the base, the work is in.
  base=$(git symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null | sed 's|^refs/remotes/origin/||')
  base="${base:-main}"
  if git merge-base --is-ancestor HEAD "origin/${base}" 2>/dev/null; then
    signal='pr_merged'
  fi
fi

[ -n "$signal" ] || exit 0

payload=$(printf '{"branch":"%s","signal":"%s"}' "$(kanbai_json_escape "$branch")" "$signal")
if resolve_ids; then
  result=$(kanbai_api POST "/projects/${project_id}/repos/${repo_id}/advance" "$payload") || result=''
  if [ -n "$result" ]; then
    new=$(kanbai_json_field "$result" to)
    [ -n "$new" ] || new=$(kanbai_json_field "$result" status)
    [ -n "$new" ] && rewrite_session "$new" "$now"
  fi
fi
exit 0
