#!/usr/bin/env bash
# Author: jcsoftdev
#
# The hooks are shell, so nothing else in this repository can cover them.
#
# Every case here is a way these hooks have already been designed wrong once,
# or a promise the rest of the design leans on:
#
#   * A hook must never cost the session anything — no hang, no error, no
#     output it was not asked for.
#   * `.git` is a FILE in a worktree, so a literal `.git/kanbai` path fails
#     exactly where feature branches are written.
#   * A branch name contains `/`, so anything naming a file after one either
#     creates stray directories or collides after sanitisation.
#   * An unreachable API must cost the session a bounded wait, not an unbounded
#     one.
#   * The edit path must make NO network call in the common case. That is the
#     whole reason the session file exists, so it is asserted rather than
#     assumed.
set -uo pipefail

HOOKS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PASS=0
FAIL=0

ok()   { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL %s\n     %s\n' "$1" "${2:-}"; }

# Every hook runs with HOME pointed at a scratch dir so a real
# ~/.kanbai/credentials on the developer's machine can never make these pass or
# fail by accident.
run_hook() {
  local script="$1" dir="$2"; shift 2
  ( cd "$dir" && HOME="$TMP/home" "$@" bash "$HOOKS_DIR/$script" ) 2>/dev/null
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/home"

# --- A plain repo with no kanbai anything ------------------------------------
REPO="$TMP/repo"
mkdir -p "$REPO"
git -C "$REPO" init -q
git -C "$REPO" config user.email t@example.com
git -C "$REPO" config user.name t
git -C "$REPO" commit -q --allow-empty -m init
git -C "$REPO" checkout -q -b feat/has/slashes

echo "unbound repository"

out=$(run_hook kanbai-context.sh "$REPO"); rc=$?
[ $rc -eq 0 ] && ok "context exits 0" || bad "context exits 0" "exit $rc"
# It may SAY tracking is off — that is its one allowed message — but it must not
# leave state behind for a directory it could not resolve.
[ ! -e "$REPO/.git/kanbai/session.json" ] && ok "context writes no session file" \
  || bad "context writes no session file" "session.json exists"

out=$(run_hook kanbai-advance.sh "$REPO"); rc=$?
[ $rc -eq 0 ] && ok "advance exits 0" || bad "advance exits 0" "exit $rc"
[ -z "$out" ] && ok "advance is silent" || bad "advance is silent" "printed: $out"

# --- A branch name with slashes ----------------------------------------------
echo "branch name containing '/'"
mkdir -p "$REPO/.git/kanbai"
cat > "$REPO/.git/kanbai/session.json" <<JSON
{"branch":"feat/has/slashes","status":"in_progress","task_id":"t-1","project":"P","repo_slug":"api","pr_checked_at":$(date +%s)}
JSON
out=$(run_hook kanbai-advance.sh "$REPO"); rc=$?
[ $rc -eq 0 ] && ok "advance survives a slashed branch" || bad "advance survives a slashed branch" "exit $rc"
# The branch is a FIELD, never a filename. A stray directory here is the bug.
[ ! -d "$REPO/.git/kanbai/feat" ] && ok "no directory named after the branch" \
  || bad "no directory named after the branch" ".git/kanbai/feat exists"

# --- The common case makes no network call ------------------------------------
echo "an already-advanced task"
# `curl` is shadowed by a stub that records every invocation. If the hook
# reaches the network on an in_progress task, this file appears.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/curl" <<'STUB'
#!/usr/bin/env bash
echo "$@" >> "$CURL_LOG"
exit 0
STUB
chmod +x "$TMP/bin/curl"
export CURL_LOG="$TMP/curl.log"
: > "$CURL_LOG"

( cd "$REPO" && HOME="$TMP/home" PATH="$TMP/bin:$PATH" CURL_LOG="$CURL_LOG" \
  bash "$HOOKS_DIR/kanbai-advance.sh" ) >/dev/null 2>&1
[ ! -s "$CURL_LOG" ] && ok "advance makes no network call when status is in_progress" \
  || bad "advance makes no network call when status is in_progress" "$(cat "$CURL_LOG")"

# --- A worktree, where .git is a FILE ----------------------------------------
echo "git worktree"
WT="$TMP/wt"
git -C "$REPO" worktree add -q -b wt-branch "$WT" >/dev/null 2>&1
if [ -f "$WT/.git" ]; then
  ok "the fixture really is a worktree (.git is a file)"
else
  bad "the fixture really is a worktree" ".git is not a file — the case below proves nothing"
fi
out=$(run_hook kanbai-context.sh "$WT"); rc=$?
[ $rc -eq 0 ] && ok "context exits 0 inside a worktree" || bad "context exits 0 inside a worktree" "exit $rc"
out=$(run_hook kanbai-advance.sh "$WT"); rc=$?
[ $rc -eq 0 ] && ok "advance exits 0 inside a worktree" || bad "advance exits 0 inside a worktree" "exit $rc"

# --- The hook actually reaches the network ------------------------------------
#
# THE CASE THAT MATTERS MOST, and the one every other assertion here was happy
# without. `timeout` is GNU coreutils and DOES NOT EXIST on macOS: written as
# `timeout 3 curl ...` these hooks failed with 127 before curl ever ran, made
# no request at all, and reported nothing — the tracking layer silently doing
# nothing for every macOS user while every "exits 0" and "returns fast" test
# above stayed green. Silence is indistinguishable from success unless
# something asserts the call HAPPENED.
echo "the network is actually reached"
mkdir -p "$TMP/home/.kanbai"
cat > "$TMP/home/.kanbai/credentials" <<'CRED'
KANBAN_API_URL=http://127.0.0.1:9/api
KANBAN_API_KEY=sk-smoke-test
CRED
chmod 600 "$TMP/home/.kanbai/credentials"

: > "$CURL_LOG"
( cd "$REPO" && HOME="$TMP/home" PATH="$TMP/bin:$PATH" CURL_LOG="$CURL_LOG" \
  bash "$HOOKS_DIR/kanbai-context.sh" ) >/dev/null 2>&1
if [ -s "$CURL_LOG" ]; then
  ok "context issues a request when it holds a credential"
else
  bad "context issues a request when it holds a credential" \
      "no curl was invoked — the hook gave up before the network"
fi
# And it must be bounded by curl's OWN flags, not by an external binary that is
# absent on macOS.
grep -q -- '--max-time' "$CURL_LOG" \
  && ok "the request is bounded by curl's own --max-time" \
  || bad "the request is bounded by curl's own --max-time" "$(cat "$CURL_LOG")"

# --- A HANGING API ------------------------------------------------------------
echo "hanging API"
mkdir -p "$TMP/home/.kanbai"

# A server that ACCEPTS the connection and then never answers. This is the case
# that matters and it is easy to fake wrongly: a closed port refuses instantly,
# so a hook with no timeout at all would still "return fast" and the assertion
# would pass while proving nothing. Only a socket that hangs makes the timeout
# the thing under test.
python3 - "$TMP/port" <<'PY' &
import socket, sys, time
srv = socket.socket(); srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(('127.0.0.1', 0)); srv.listen(16)
open(sys.argv[1], 'w').write(str(srv.getsockname()[1]))
held = []
deadline = time.time() + 60
while time.time() < deadline:
    srv.settimeout(1)
    try:
        conn, _ = srv.accept(); held.append(conn)   # accepted, never answered
    except socket.timeout:
        pass
PY
HANG_PID=$!
for _ in $(seq 1 50); do [ -s "$TMP/port" ] && break; sleep 0.1; done
HANG_PORT=$(cat "$TMP/port" 2>/dev/null)

if [ -z "$HANG_PORT" ]; then
  bad "hanging-API fixture started" "no port file"
else
  ok "hanging-API fixture started on :$HANG_PORT"
  cat > "$TMP/home/.kanbai/credentials" <<CRED
KANBAN_API_URL=http://127.0.0.1:${HANG_PORT}/api
KANBAN_API_KEY=sk-smoke-test
CRED
  chmod 600 "$TMP/home/.kanbai/credentials"

  start=$(date +%s)
  run_hook kanbai-context.sh "$REPO" >/dev/null; rc=$?
  elapsed=$(( $(date +%s) - start ))
  [ $rc -eq 0 ] && ok "context exits 0 against a hanging API" || bad "context exits 0 against a hanging API" "exit $rc"
  # It really did hang: without a timeout this waits forever. One 3s timeout
  # plus startup; 10 leaves room for a slow machine and still fails loudly if
  # a curl ever runs unwrapped.
  [ "$elapsed" -ge 2 ] && ok "the fixture really hangs (waited ${elapsed}s)" \
    || bad "the fixture really hangs" "returned in ${elapsed}s — the timeout was never exercised"
  [ "$elapsed" -le 10 ] && ok "context returns bounded in ${elapsed}s" \
    || bad "context returns bounded" "took ${elapsed}s"
fi
kill "$HANG_PID" 2>/dev/null

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
