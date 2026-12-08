#!/usr/bin/env bash
# guard-test: feeds Claude Code PreToolUse payloads to hooks/ack-git-guard.py and hooks/ack-asset-guard.py in a
# scratch project linked to this kit, and in a scratch copy of the kit linked to itself (maintainer mode on/off).
# Git config is forced through GIT_CONFIG_* env, so the user's config is not touched.
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
s="$(mktemp -d)"; trap 'rm -rf "$s"' EXIT
fails=0

payload() { # <tool> <json tool_input> <cwd>
  python3 -c 'import json,sys; print(json.dumps({"hook_event_name":"PreToolUse","tool_name":sys.argv[1],"tool_input":json.loads(sys.argv[2]),"cwd":sys.argv[3]}))' "$1" "$2" "$3"
}
run() { # <guard> <maintainer true|false> <waived true|false> <expect allow|deny> <tool> <json> [cwd]
  local out got cwd="${7:-$PWD}"
  out="$(payload "$5" "$6" "$cwd" | GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=ack.maintainer GIT_CONFIG_VALUE_0="$2" \
         GIT_CONFIG_KEY_1=ack.bootstrapWaived GIT_CONFIG_VALUE_1="$3" python3 "$1")"
  case "$out" in *'"permissionDecision": "deny"'*) got=deny ;; *) got=allow ;; esac
  if [ "$got" = "$4" ]; then echo "ok    $(basename "$1" .py) maint=$2 $4 $5 $6"
  else echo "FAIL  $(basename "$1" .py) maint=$2 expected $4, got $got: $5 $6"; fails=$((fails + 1)); fi
}

# ---------- project linked to the kit
p="$s/proj"; mkdir -p "$p" && cd "$p"
git init -q -b develop && git config user.email t@t && git config user.name t
cp -R "$kit/tests/fixtures/project/." . && printf '.godot/\n' > .gitignore && git add . && git commit -qm init
"$kit/bin/ack-link" </dev/null >/dev/null
GG="$p/.claude/ack/hooks/ack-git-guard.py"; AG="$p/.claude/ack/hooks/ack-asset-guard.py"
gsh()   { run "$GG" false true "$1" Bash "{\"command\":\"$2\",\"description\":\"git status check\"}"; }
gedit() { run "$GG" false true "$1" "$2" "{\"file_path\":\"$3\"}"; }
ash()   { run "$AG" false true "$1" Bash "{\"command\":\"$2\"}"; }
aedit() { run "$AG" false true "$1" "$2" "{\"file_path\":\"$3\"}"; }

gsh deny  "git status"
gsh deny  "cd sub && git commit -am x"
gsh deny  "/usr/bin/git push"
gsh allow ".claude/ack/tools/ack-git status"
gsh allow ".claude/ack/tools/ack-git commit -m 'fix git ignore rules'"
gsh deny  ".claude/ack/tools/ack-git status && git push"
gsh deny  ".claude/ack/tools/ack-git status; git push"
gsh deny  ".claude/ack/tools/ack-git log \$(git rev-parse HEAD)"
gsh allow "ls .gitignore .github"
gsh allow "cat .git/HEAD"
gsh allow "echo digit"
gsh deny  "rm -rf .claude/ack"
gsh deny  "echo '{}' > .claude/settings.local.json"
gsh deny  "sed -i s/a/b/ .claude/settings.json"
gsh deny  "cp x $kit/tools/ack-git"
gsh deny  "rm -rf $kit"
gsh allow "cat .claude/settings.local.json"
gsh allow "ls $kit/tools 2>&1"
gedit allow Edit  "$p/player/player.gd"
gedit allow Write "player/new.gd"
gedit deny  Edit  "$p/.claude/ack/tools/ack-git"
gedit deny  Write "$p/.claude/settings.json"
gedit deny  Edit  "$p/.claude/settings.local.json"
gedit deny  Edit  "$kit/agents/ack-explorer.md"
gedit deny  Write ".git/hooks/pre-commit"
gedit deny  MultiEdit "$p/.git/config"
run "$GG" false true allow Bash '"not a dict"'
run "$GG" false true allow Read "{\"file_path\":\"$p/.claude/settings.json\"}"

# bootstrap gate: edits blocked until @ack/bootstrap-done is on develop (or waived)
mkdir -p @ack && git add -A >/dev/null 2>&1; git commit -qm docs >/dev/null 2>&1
run "$GG" false false deny  Edit "{\"file_path\":\"$p/player/player.gd\"}"
run "$GG" false true  allow Edit "{\"file_path\":\"$p/player/player.gd\"}"
git checkout -qb ack/chore/ack-bootstrap
run "$GG" false false allow Edit "{\"file_path\":\"$p/player/player.gd\"}"
git checkout -q develop && echo x > @ack/bootstrap-done && git add @ack && git commit -qm boot
run "$GG" false false allow Edit "{\"file_path\":\"$p/player/player.gd\"}"

aedit allow Edit  "$p/project.godot"
aedit allow Write "$p/project.godot"
aedit deny  Write "$p/.godot/editor/x.cfg"
aedit deny  Edit  "$p/player/player.gd.uid"
aedit deny  Write "icon.svg.import"
aedit deny  Edit  "$p/export_presets.cfg"
aedit allow Edit  "$p/player/player.tscn"
aedit allow Edit  "$p/my.godot.notes.md"
aedit allow Write "$p/game.gd"
ash allow "sed -i s/a/b/ project.godot"
ash deny  "sed -i s/a/b/ export_presets.cfg"
git config ack.projectSettings readonly
aedit deny  Edit  "$p/project.godot"
ash deny  "sed -i s/a/b/ project.godot"
aedit allow Edit  "$p/game.gd"
git config --unset ack.projectSettings
ash deny  "rm -rf .godot"
ash deny  "echo x > player/player.gd.uid"
ash allow "cat project.godot"
ash allow "grep -n autoload project.godot"
ash allow ".claude/ack/tools/ack-godot-check --all > /dev/null"
ash allow "ls .godot"
ash allow ".claude/ack/tools/ack-project-settings input add jump key:Space joy:a"
ash allow ".claude/ack/tools/ack-export run all"
ash allow "cp /tmp/x.godot project.godot"
ash deny  "cp /tmp/x.cfg export_presets.cfg"
ash allow "echo uid > notes.txt"

# PowerShell tool (Claude Code on Windows): cmdlets, aliases and backslash paths
psh() { # <expect> <guard> <raw command>
  run "$2" false true "$1" PowerShell "$(python3 -c 'import json,sys; print(json.dumps({"command": sys.argv[1]}))' "$3")"
}
psh deny  "$GG" 'git push --force'
psh deny  "$GG" 'Remove-Item -Recurse .claude\ack'
psh deny  "$GG" "Set-Content .claude\settings.json '{}'"
psh deny  "$GG" 'del .claude\ack\hooks\ack_hook.py'
psh deny  "$AG" "'x' | Out-File -FilePath export_presets.cfg"
psh allow "$AG" "'x' | Out-File -FilePath project.godot"
psh deny  "$AG" 'Remove-Item .godot\imported -Recurse'
psh deny  "$AG" 'ri player\player.gd.uid'
psh allow "$AG" 'Get-Content project.godot'
psh allow "$GG" 'Get-ChildItem .claude\ack\tools'
psh allow "$GG" 'Get-Content README.md 2>$null'
psh allow "$GG" "Set-Content player\notes.txt 'x'"

# ---------- project with a copied install: the kit dir comes from .ack/kit.lock
c="$s/copied"; mkdir -p "$c" && cd "$c"
git init -q -b develop && git config user.email t@t && git config user.name t
cp -R "$kit/tests/fixtures/project/." . && printf '.godot/\n' > .gitignore && git add . && git commit -qm init
"$kit/bin/ack-link" --copy </dev/null >/dev/null
CG="$c/.claude/ack/hooks/ack-git-guard.py"
run "$CG" false true deny  Bash "{\"command\":\"rm -rf $kit\"}"
run "$CG" false true deny  Edit "{\"file_path\":\"$kit/hooks/ack_hook.py\"}"
run "$CG" false true allow Bash "{\"command\":\"cat $kit/README.md\"}"
psh deny  "$CG" "Remove-Item -Recurse -Force $kit"
grep -q '"matcher": "Bash|PowerShell|' "$c/.claude/settings.json" && echo "ok    hooks matcher covers PowerShell" \
  || { echo "FAIL  hooks matcher does not cover PowerShell"; fails=$((fails + 1)); }
cd "$p"

# ---------- scratch copy of the kit, linked to itself (maintainer mode)
k="$s/ack-kit"; mkdir -p "$k" && cp -R "$kit/." "$k/" && rm -rf "$k/.git" "$k/.claude" "$k/.ack"
cd "$k" && git init -q -b develop && git config user.email t@t && git config user.name t && git add . && git commit -qm kit
"$k/bin/ack-link" </dev/null >/dev/null
KG="$k/.claude/ack/hooks/ack-git-guard.py"
medit() { run "$KG" "$1" true "$2" Edit "{\"file_path\":\"$3\"}"; }
msh()   { run "$KG" "$1" true "$2" Bash "{\"command\":\"$3\"}"; }
for f in README.md "$k/agents/ack-explorer.md" skills/ack-verify/SKILL.md templates/plan.md.tmpl bin/ack-install rules/ack-gdscript.md; do
  medit true  allow "$f"
  medit false deny  "$k/$f"
done
for f in tools/ack-git "$k/tools/ack-plan" hooks/ack-git-guard.py "$k/hooks/ack_hook.py" .claude/ack/tools/ack-git .git/config .claude/settings.local.json; do
  medit true deny "$f"
done
msh true  allow "sed -i s/a/b/ README.md"
msh true  deny  "sed -i s/a/b/ tools/ack-git"
msh true  deny  "rm -rf hooks"
msh true  deny  "rm -rf $k"
msh true  deny  "git status"

[ "$fails" -eq 0 ] && echo "guard-test: all passed" || { echo "guard-test: $fails failed"; exit 1; }
