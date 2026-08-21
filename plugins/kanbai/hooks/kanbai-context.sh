#!/usr/bin/env bash
# Author: jcsoftdev
#
# SessionStart. The ONE network round trip a session makes for tracking.
#
# It resolves the directory to a repo, reads the branch, reports `session_start`
# to the server, caches the answer in session.json, and injects one line of
# context. Every later hook reads that file instead of the network.
#
# Exits 0 in every path, including every failure path. See kanbai-lib.sh.
set -uo pipefail
# shellcheck source=./kanbai-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/kanbai-lib.sh"

# Not a git repository — nothing here is about a branch, so there is nothing to
# say. Silent, not a warning: most directories are not kanbai projects.
branch=$(kanbai_branch) || exit 0
[ -n "$branch" ] || exit 0

# No credential. Said ONCE, here, in the context line — never as a prompt and
# never again on any later hook. A person who has not run /kanbai-init has not
# opted into this, and nagging them per tool call would be the tracking layer
# interrupting the coding session it exists to serve.
if ! kanbai_load_credentials; then
  kanbai_emit_context "kanbai: tracking is off — no credential on this machine. Run /kanbai-init to set one up. Do not mention this again unless asked."
  exit 0
fi

workspace=$(kanbai_api GET "/projects/workspace/resolve?path=$(pwd)") || workspace=''
if [ -z "$workspace" ]; then
  # A 404 here is the ordinary state of an unbound directory, not a fault.
  kanbai_emit_context "kanbai: this directory is not linked to a kanbai project. Run /kanbai-init to link it. Do not mention this again unless asked."
  exit 0
fi

project_id=$(kanbai_json_field "$workspace" project_id)
project_name=$(kanbai_json_field "$workspace" name)
repo_id=$(kanbai_json_field "$workspace" repo_id)
repo_slug=$(kanbai_json_field "$workspace" repo_slug)

# repo_id is what every branch lookup is keyed by, and it arrives on this same
# response precisely so a session never has to call list_repos and guess which
# repo a directory is.
if [ -z "$project_id" ] || [ -z "$repo_id" ]; then
  exit 0
fi

payload=$(printf '{"branch":"%s","signal":"session_start"}' "$(kanbai_json_escape "$branch")")
result=$(kanbai_api POST "/projects/${project_id}/repos/${repo_id}/advance" "$payload") || result=''

if [ -z "$result" ]; then
  # No task on this branch. Worth saying, because it is the entry point to
  # /kanbai-track — but the session file is still written so later hooks know
  # the answer was "nothing" and do not re-ask on every edit.
  printf '{"branch":"%s","status":"","task_id":"","project":"%s","repo_slug":"%s","pr_checked_at":0}' \
    "$(kanbai_json_escape "$branch")" "$(kanbai_json_escape "$project_name")" "$(kanbai_json_escape "$repo_slug")" \
    | kanbai_write_session
  kanbai_emit_context "kanbai: ${project_name} · repo ${repo_slug} · branch ${branch} — no task is linked to this branch. /kanbai-track proposes tasks from the diff when the human wants them."
  exit 0
fi

# Two tasks share this branch. The server refused to guess and so does this: it
# lists them and moves nothing. A shell hook has no human to ask; the session
# does.
if printf '%s' "$result" | grep -q '"ambiguous"'; then
  titles=$(printf '%s' "$result" | sed -n 's/.*"title"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | paste -sd '; ' -)
  kanbai_emit_context "kanbai: ${project_name} · repo ${repo_slug} · branch ${branch} — MORE THAN ONE task is linked to this branch (${titles}). Nothing was moved. Ask the human which one this session is for."
  exit 0
fi

task_id=$(kanbai_json_field "$result" task_id)
# `advance` answers either { from, to } when it moved the task or
# { status, unchanged } when it did not. Reading `to` first and falling back to
# `status` covers both without the hook having to know which happened.
status=$(kanbai_json_field "$result" to)
[ -n "$status" ] || status=$(kanbai_json_field "$result" status)

printf '{"branch":"%s","status":"%s","task_id":"%s","project":"%s","repo_slug":"%s","pr_checked_at":0}' \
  "$(kanbai_json_escape "$branch")" "$status" "$task_id" \
  "$(kanbai_json_escape "$project_name")" "$(kanbai_json_escape "$repo_slug")" \
  | kanbai_write_session

kanbai_emit_context "kanbai: ${project_name} · repo ${repo_slug} · branch ${branch} → task ${task_id} [${status}]. Tracking is automatic; do not call kanbai tools to move this task unless the human asks."
exit 0
