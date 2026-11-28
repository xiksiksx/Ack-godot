#!/usr/bin/env bash
# install-test: ack-install / ack-link / ack-update / ack-doctor on a scratch Godot project, linked and copied.
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
s="$(mktemp -d)"; trap 'rm -rf "$s"' EXIT
fails=0
ok() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "ok    $d"; else echo "FAIL  $d"; fails=$((fails + 1)); fi; }
has() { local d="$1" pat="$2" out; shift 2; out="$("$@" 2>&1)"
  if grep -q -- "$pat" <<<"$out"; then echo "ok    $d"; else echo "FAIL  $d"; echo "$out" | sed 's/^/      /' | head -20; fails=$((fails + 1)); fi; }

mkproj() { # <dir>
  mkdir -p "$1" && cd "$1" && git init -q -b develop && git config user.email t@t && git config user.name t
  cp -R "$kit/tests/fixtures/project/." . && git add . && git commit -qm init
}

# --- linked install
mkproj "$s/linked"
has "install runs"                     "NEXT: start 'claude'" "$kit/bin/ack-install" </dev/null
ok  "on the bootstrap branch"          bash -c '[ "$(git branch --show-current)" = ack/chore/ack-bootstrap ]'
ok  "agents linked"                    bash -c "[ \"\$(readlink .claude/agents/ack-orchestrator.md)\" = '$kit/agents/ack-orchestrator.md' ]"
ok  "skills linked"                    test -f .claude/skills/ack-verify/SKILL.md
ok  "rules linked, no safety rule"     bash -c 'test -L .claude/rules/ack-gdscript.md && ! test -e .claude/rules/ack-safety.md'
ok  "tools dir linked"                 bash -c "[ \"\$(readlink .claude/ack/tools)\" = '$kit/tools' ]"
ok  "hooks in settings.local.json"     grep -q 'ack-git-guard.py' .claude/settings.local.json
ok  "read-only tools allowed"          grep -q 'ack-godot-check' .claude/settings.local.json
ok  "settings.json untouched"          test ! -e .claude/settings.json
ok  "links excluded from git"          bash -c 'grep -qx "/.claude/ack/tools" .git/info/exclude && grep -qx "/.claude/settings.local.json" .git/info/exclude'
ok  ".godot/ ignored"                  git check-ignore -q .godot/x
ok  "CLAUDE.md created with kit block" bash -c 'grep -q "kit:begin" CLAUDE.md && grep -q "Godot \*\*4.4\*\*" CLAUDE.md'
ok  "@ack docs created"                bash -c 'test -f @ack/ARCHITECTURE.md && test -f @ack/DECISIONS.md && test -f @ack/plans/agentic-configuration.plan.md'
ok  "kit version stamped"              bash -c "[ \"\$(cat @ack/.kit-version)\" = \"\$(cat '$kit/VERSION')\" ]"
ok  "git status shows no kit links"    bash -c '! git status --porcelain | grep -q "\.claude/\(agents\|ack\|settings.local\)"'
has "doctor: kit block current"        "kit block is current" .claude/ack/tools/ack-doctor
has "doctor: bootstrap problem"        "PROBLEM: bootstrap not merged" .claude/ack/tools/ack-doctor
has "doctor: Godot project noted"      "note: Godot project:" .claude/ack/tools/ack-doctor
ok  "re-link is idempotent"            bash -c "'$kit/bin/ack-link' </dev/null | grep -q '^ok       .claude/ack/tools'"
cp .claude/settings.local.json "$s/before.json"; "$kit/bin/ack-link" </dev/null >/dev/null
ok  "settings merge is idempotent"     cmp -s .claude/settings.local.json "$s/before.json"
python3 - <<'PY'
import json; p = ".claude/settings.local.json"; d = json.load(open(p))
d["hooks"]["PreToolUse"].append({"matcher": "Bash", "hooks": [{"type": "command", "command": "echo mine"}]})
d.setdefault("env", {})["X"] = "1"; json.dump(d, open(p, "w"))
PY
"$kit/bin/ack-link" </dev/null >/dev/null
ok  "foreign hooks and keys are kept"  bash -c 'grep -q "echo mine" .claude/settings.local.json && grep -q "\"X\"" .claude/settings.local.json && [ "$(grep -c ack-git-guard.py .claude/settings.local.json)" = 1 ]'
rm .claude/settings.local.json
has "doctor: missing hooks reported"   "hook ack-git-guard is not registered" .claude/ack/tools/ack-doctor
"$kit/bin/ack-link" </dev/null >/dev/null
sed -i.bak 's/^- `main` is \*\*untouchable/- `main` is **UNTOUCHABLE/' CLAUDE.md && rm CLAUDE.md.bak
has "doctor: stale kit block"          "kit block is stale" .claude/ack/tools/ack-doctor
has "update refreshes the kit block"   "kit block: updated" "$kit/bin/ack-update"
echo x > @ack/bootstrap-done && .claude/ack/tools/ack-git add . >/dev/null && .claude/ack/tools/ack-git commit -m "bootstrap" >/dev/null
.claude/ack/tools/ack-integrate --user-requested -m "Bootstrap: ACK docs and configuration plan" >/dev/null 2>&1
has "doctor ready after bootstrap"     "^ready$" env GODOT=/bin/true .claude/ack/tools/ack-doctor

# --- copied install
mkproj "$s/copied"
has "copied install runs"              "NEXT:" "$kit/bin/ack-install" --copy </dev/null
ok  "agents are real files"            bash -c 'test -f .claude/agents/ack-explorer.md && ! test -L .claude/agents/ack-explorer.md'
ok  "tools are real files"             bash -c 'test -x .claude/ack/tools/ack-git && ! test -L .claude/ack/tools'
ok  "hooks in shared settings.json"    bash -c 'grep -q ack-asset-guard.py .claude/settings.json && ! test -e .claude/settings.local.json'
ok  "sums recorded"                    grep -q '^sum=.*  .claude/ack/tools/ack-git$' .ack/kit.lock
ok  "copied ack-plan finds templates"  bash -c '.claude/ack/tools/ack-plan --help >/dev/null'
echo "# local" >> .claude/agents/ack-explorer.md
has "edited copy is kept"              "SKIPPED  .claude/agents/ack-explorer.md has local edits" "$kit/bin/ack-update"
has "doctor notes the edit"            "local edits.*ack-explorer.md" .claude/ack/tools/ack-doctor
has "--force overwrites"               "updated  .claude/agents/ack-explorer.md" "$kit/bin/ack-update" --force

# --- guest profile keeps the project's CLAUDE.md
mkproj "$s/guest"
echo "# my rules" > CLAUDE.md && git add CLAUDE.md && git commit -qm rules
"$kit/bin/ack-install" --guest </dev/null >/dev/null 2>&1
ok  "guest: CLAUDE.md untouched"       bash -c '[ "$(cat CLAUDE.md)" = "# my rules" ]'
ok  "guest: safety rule linked"        test -L .claude/rules/ack-safety.md

[ "$fails" -eq 0 ] && echo "install-test: all passed" || { echo "install-test: $fails failed"; exit 1; }
