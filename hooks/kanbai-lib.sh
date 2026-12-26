#!/usr/bin/env bash
# Author: jcsoftdev
#
# Shared by kanbai-context.sh and kanbai-advance.sh. Sourced, never executed.
#
# THE ONE RULE IN THIS FILE: a hook must never cost the session anything. Not a
# hang, not an error, not a prompt. Everything below either succeeds quickly or
# gets out of the way silently. The session is a coding session; a tracking
# layer that cannot reach its server has no business interrupting it.

# `set -e` is deliberately NOT used. Under it, any command returning non-zero
# kills the hook mid-way — including the ordinary "no task on this branch" 404
# and every `grep` that finds nothing. Each call site checks what it cares
# about instead.
set -uo pipefail

# --- Credential ---------------------------------------------------------------
#
# A hook is a shell script. It is not the MCP client, it does not share that
# process, and it cannot borrow its credential. Users on the stdio/API-key lane
# already export KANBAN_API_KEY; users on the OAuth lane hold NO key at all —
# their token lives inside the MCP client and never reaches the shell. Reading
# only the environment would ship a feature that silently does nothing for that
# entire cohort, so `kanbai-init` writes a file and both lanes read it.
#
# The environment WINS when set, so a developer who exports the key per shell
# never has to keep the two in sync. Next comes the plugin's own `api_key`
# option, which Claude Code asks for, keeps in its credential store and exports
# to hooks as CLAUDE_PLUGIN_OPTION_API_KEY — the only lane where the key never
# passes through the conversation. The file is last.
KANBAI_CREDENTIALS="${KANBAI_CREDENTIALS:-$HOME/.kanbai/credentials}"

kanbai_load_credentials() {
  KANBAN_API_KEY="${KANBAN_API_KEY:-${CLAUDE_PLUGIN_OPTION_API_KEY:-}}"
  if [ -z "${KANBAN_API_KEY:-}" ] && [ -r "$KANBAI_CREDENTIALS" ]; then
    # Parsed line by line rather than `source`d: this file holds a secret and
    # is edited by hand, and `source` would execute anything a stray backtick
    # or `$(...)` put in it. Only two keys are read, and only their literal
    # values.
    while IFS='=' read -r key value; do
      case "$key" in
        KANBAN_API_KEY) [ -z "${KANBAN_API_KEY:-}" ] && KANBAN_API_KEY="$value" ;;
        KANBAN_API_URL) [ -z "${KANBAN_API_URL:-}" ] && KANBAN_API_URL="$value" ;;
      esac
    done < "$KANBAI_CREDENTIALS"
  fi

  # Production, not localhost. Someone developing kanbai itself has
  # KANBAN_API_URL exported or written by kanbai-init and never reaches this
  # line; everyone who installed from the landing does, and pointing THEM at a
  # localhost that is not running would make the plugin silently do nothing on
  # the very first session.
  KANBAN_API_URL="${KANBAN_API_URL:-https://api.kanbai.jcsoftdev.com/api}"
  KANBAN_API_URL="${KANBAN_API_URL%/}"
  [ -n "${KANBAN_API_KEY:-}" ]
}

# --- Bounded execution --------------------------------------------------------
#
# `timeout` DOES NOT EXIST ON macOS. It is GNU coreutils, absent from a stock
# install, and `timeout 3 curl ...` there does not time anything out — it fails
# with 127 "command not found" before curl ever runs. A hook written that way
# makes no network call at all on a Mac and reports nothing, so the whole
# tracking layer silently does nothing for every macOS user. Found by a smoke
# test that asserted the hook actually reaches the network, which is why that
# assertion exists.
#
# For HTTP the fix needs no external binary at all: curl bounds itself.
# `--max-time` caps the whole request and `--connect-timeout` caps the part
# that hangs on a black-holed host.
#
# For anything that is NOT curl (`gh`, below) there is no built-in, so this
# runs the command in the background and kills it. Deliberately not reaching
# for `gtimeout`: a hook that behaves differently depending on whether someone
# ran `brew install coreutils` is a hook nobody can reason about.
kanbai_run_bounded() {
  local seconds="$1"; shift
  "$@" &
  local pid=$!
  local waited=0
  while kill -0 "$pid" 2>/dev/null; do
    [ "$waited" -ge "$seconds" ] && { kill -9 "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; return 124; }
    sleep 1
    waited=$((waited + 1))
  done
  wait "$pid"
}

# --- HTTP ---------------------------------------------------------------------
#
# The time bound is load-bearing. Without it SessionStart hangs on a dead or
# slow server and the developer waits on a feature they never asked for.
# `-f` makes curl exit non-zero on 4xx/5xx so a caller can distinguish "no task
# here" from a body it should parse. Both are checked by the smoke test.
kanbai_api() {
  local method="$1" path="$2" body="${3:-}"
  if [ -n "$body" ]; then
    curl -sf --connect-timeout 2 --max-time 3 -X "$method" "${KANBAN_API_URL}${path}" \
      -H "x-api-key: ${KANBAN_API_KEY}" \
      -H 'content-type: application/json' \
      -d "$body" 2>/dev/null
  else
    curl -sf --connect-timeout 2 --max-time 3 -X "$method" "${KANBAN_API_URL}${path}" \
      -H "x-api-key: ${KANBAN_API_KEY}" 2>/dev/null
  fi
}

# Resolves the current directory to its project and repo. The path goes through
# curl's own encoder: pasted into the URL, a directory with a space in its name
# makes curl reject the whole URL, and the hook then reports a linked directory
# as not linked.
kanbai_resolve_workspace() {
  curl -sf --connect-timeout 2 --max-time 3 -G "${KANBAN_API_URL}/projects/workspace/resolve" \
    -H "x-api-key: ${KANBAN_API_KEY}" \
    --data-urlencode "path=$(pwd)" 2>/dev/null
}

# --- Session file -------------------------------------------------------------
#
# `git rev-parse --git-dir` and NOT a literal `.git/`, because in a worktree
# `.git` is a FILE and `mkdir -p .git/kanbai` fails outright there. A hook that
# only works on the primary checkout is a hook that is off exactly when a
# feature branch is being written.
kanbai_session_file() {
  local git_dir
  git_dir=$(git rev-parse --git-dir 2>/dev/null) || return 1
  printf '%s/kanbai/session.json' "$git_dir"
}

kanbai_branch() {
  git rev-parse --abbrev-ref HEAD 2>/dev/null
}

# Reads one string field out of session.json without a JSON parser, because a
# hook cannot assume `jq` is installed and must not fail when it is not.
# Deliberately limited to flat string/number fields, which is all this file has.
kanbai_json_field() {
  local json="$1" field="$2"
  printf '%s' "$json" \
    | sed -n "s/.*\"${field}\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" \
    | head -1
}

kanbai_json_number() {
  local json="$1" field="$2"
  printf '%s' "$json" \
    | sed -n "s/.*\"${field}\"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p" \
    | head -1
}

# JSON string escaping for the values this plugin writes. Branch names and task
# titles are the risky inputs: a title containing a quote would otherwise
# produce a session.json that the next hook silently fails to read.
kanbai_json_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\t/\\t/g'
}

kanbai_write_session() {
  local file
  file=$(kanbai_session_file) || return 1
  mkdir -p "$(dirname "$file")" 2>/dev/null || return 1
  cat > "$file"
}

kanbai_read_session() {
  local file
  file=$(kanbai_session_file) || return 1
  [ -r "$file" ] || return 1
  cat "$file"
}

# --- Context injection --------------------------------------------------------
#
# One line, on stdout, in the shape Claude Code reads for SessionStart.
kanbai_emit_context() {
  local text escaped
  text="$1"
  escaped=$(kanbai_json_escape "$text")
  printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}' "$escaped"
}
