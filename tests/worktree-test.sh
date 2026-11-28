#!/usr/bin/env bash
# worktree-test: session lock (one checkout = one branch) and the worktrees=on option, in a scratch repo.
# ACK_SESSION_PID stands in for the agent host process (the owner of the lock).
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
G="$kit/tools/ack-git"; D="$kit/tools/ack-doctor"
s="$(cd "$(mktemp -d)" && pwd -P)"
sleep 300 & sleeper=$!; disown
trap 'kill $sleeper 2>/dev/null; rm -rf "$s"' EXIT
sleep 300 & me=$!; disown; trap 'kill $sleeper $me 2>/dev/null; rm -rf "$s"' EXIT
mkdir "$s/repo" && cd "$s/repo"
git init -q -b develop && git config user.email t@t && git config user.name t
mkdir @ack && echo x > @ack/bootstrap-done && git add . && git commit -qm init

fails=0
ok() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "ok    $d"; else echo "FAIL  $d"; fails=$((fails + 1)); fi; }
no() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "FAIL  $d (expected refusal)"; fails=$((fails + 1)); else echo "ok    $d"; fi; }
host() { ACK_SESSION_PID="$me" "$@"; }

ok "host session takes the lock"              host "$G" branch feature/b
ok "lock file records branch"                 grep -qx branch=ack/feature/b .ack/session.lock
ok "same session may switch"                  host "$G" switch develop
ok "lock status"                              host "$G" lock status
# Another live session: a lock owned by the sleeper pid with a fresh timestamp.
printf 'pid=%s\nbranch=ack/feature/x\nplan=x\ntime=%s\n' "$sleeper" "$(date +%s)" > .ack/session.lock
no "other live session blocks switch"         host "$G" switch ack/feature/b
no "other live session blocks branch"         host "$G" branch feature/c
no "other live session blocks lock release"   host "$G" lock release
ok "doctor shows the session lock"            bash -c "'$D' | grep -q 'session lock'"
printf 'pid=%s\nbranch=ack/feature/x\nplan=x\ntime=1\n' "$sleeper" > .ack/session.lock
ok "expired lock does not block"              host "$G" switch ack/feature/b
printf 'pid=99999999\nbranch=ack/feature/x\nplan=x\ntime=%s\n' "$(date +%s)" > .ack/session.lock
ok "dead owner does not block"                host "$G" switch develop
ok "lock release"                             host "$G" lock release
ok "lock gone"                                bash -c "[ ! -f .ack/session.lock ]"

# branch naming: a bare <type>/<slug> gets the ack/ prefix; an already-prefixed name is not doubled
ok "bare fix/bare becomes ack/fix/bare"       bash -c "'$G' branch fix/bare && [ \$(git branch --show-current) = ack/fix/bare ] && git show-ref --verify -q refs/heads/ack/fix/bare && ! git show-ref --verify -q refs/heads/fix/bare"
"$G" switch develop >/dev/null
ok "prefixed ack/fix/prefixed passes as-is"  bash -c "'$G' branch ack/fix/prefixed && [ \$(git branch --show-current) = ack/fix/prefixed ] && ! git show-ref --verify -q refs/heads/ack/ack/fix/prefixed"
"$G" switch develop >/dev/null

no "worktree add refused while worktrees off" "$G" worktree add feature/w1
mkdir -p .ack && echo worktrees=on > .ack/config
printf 'pid=%s\nbranch=ack/feature/x\nplan=x\ntime=%s\n' "$sleeper" "$(date +%s)" > .ack/session.lock
ok "worktrees on: lock not enforced"          host "$G" switch ack/feature/b
"$G" switch develop >/dev/null
ok "worktree add"                             "$G" worktree add feature/w1
ok "worktree dir exists"                      test -d "$s/repo.worktrees/w1"
ok "worktree is on ack/feature/w1"            bash -c "[ \$(git -C '$s/repo.worktrees/w1' branch --show-current) = ack/feature/w1 ]"
ok "worktree list shows it"                   bash -c "'$G' worktree list | grep -q w1"
no "worktree add refuses duplicate branch"    "$G" worktree add feature/w1
no "worktree add refuses main as base"        "$G" worktree add feature/w2 --base main
ok "worktree add fix/foo uses slug dir"       bash -c "'$G' worktree add fix/foo && [ -d '$s/repo.worktrees/foo' ] && [ \$(git -C '$s/repo.worktrees/foo' branch --show-current) = ack/fix/foo ]"
ok "worktree remove fix/foo"                  "$G" worktree remove fix/foo
ok "ack-git works inside the worktree"        bash -c "cd '$s/repo.worktrees/w1' && echo y > y.txt && '$G' add y.txt && '$G' commit -m 'in worktree'"
ok "doctor notes worktrees on"                bash -c "'$D' | grep -q 'worktrees on'"
ok "worktree remove"                          "$G" worktree remove feature/w1
ok "worktree dir gone"                        bash -c "[ ! -d '$s/repo.worktrees/w1' ]"


echo
[[ $fails -eq 0 ]] && echo "worktree tests passed" || { echo "$fails worktree test(s) failed"; exit 1; }
