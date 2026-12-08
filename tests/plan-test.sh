#!/usr/bin/env bash
# plan-test: walks the plan lifecycle in a scratch repo (new, activate, pause, integrate squash/merge,
# base branch, archive, refusals). Uses the kit's tools directly; does not touch the kit repo.
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
P="$kit/tools/ack-plan"; G="$kit/tools/ack-git"; I="$kit/tools/ack-integrate"
s="$(mktemp -d)"; trap 'rm -rf "$s"' EXIT
cd "$s"
git init -q -b develop && git config user.email t@t && git config user.name t
mkdir @ack && echo x > @ack/bootstrap-done && git add . && git commit -qm init

fails=0
ok() { # <desc> <cmd...>
  local d="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "ok    $d"; else echo "FAIL  $d"; fails=$((fails + 1)); fi
}
no() { # <desc> <cmd...> (must fail)
  local d="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "FAIL  $d (expected refusal)"; fails=$((fails + 1)); else echo "ok    $d"; fi
}
status() { "$P" show | sed -n 's/^status: //p'; }
is() { [ "$(status)" = "$1" ]; }
commit_file() { echo "$1" > "$1"; "$G" add "$1" @ack && "$G" commit -m "add $1"; }

ok "new feature/one (default integration)" "$P" new feature/one --title "One"
ok "default integration is squash"    bash -c "[ \$('$P' integration) = squash ]"
ok "new made a draft"                 is draft
no "draft cannot pause"               "$P" pause
ok "activate"                         "$P" activate
ok "pause"                            "$P" pause
ok "activate again"                   "$P" activate
ok "body file replaces the plan body" bash -c "printf '## Goal\nBody goal\n\n## Steps\n### 1. S\n- Done when: ok\n' > \"$s/body.md\" && '$P' body \"$s/body.md\" && grep -q '^Body goal' @ack/plans/one.plan.md && grep -q '^slug: one' @ack/plans/one.plan.md && ! grep -q '<What and why' @ack/plans/one.plan.md && rm \"$s/body.md\""
no "body file must start with Goal"   bash -c "echo nope > \"$s/bad.md\" && '$P' body \"$s/bad.md\"; r=\$?; rm -f \"$s/bad.md\"; exit \$r"
ok "empty decisions: note on check"   bash -c "'$P' check | grep -q '^note: decisions file of one has no decisions yet'"
ok "empty decisions: no warn on ready" bash -c "'$P' pause >/dev/null && ! '$P' activate 2>&1 | grep -q 'no decisions'"
ok "list shows header only"           bash -c "'$P' list | grep -q 'one .*active'"
ok "commit work"                      commit_file a.txt
ok "integrate squash from plan pref"  "$I" --user-requested -m "Result: a.txt exists, plan one"
ok "on develop, one commit"           bash -c "[ \$(git rev-list --count develop) -eq 2 ] && [ \$(git branch --show-current) = develop ]"
ok "plan is done on develop"          bash -c "grep -q '^status: done' @ack/plans/one.plan.md"
ok "branch deleted"                   bash -c "! git show-ref --verify -q refs/heads/ack/feature/one"

ok "new feature/two (ask)"            "$P" new feature/two --integration ask
ok "commit work two"                  commit_file b.txt
no "ask requires --strategy"          "$I" --user-requested -m "Result: b.txt exists, plan two"
ok "integrate merge"                  "$I" --user-requested --strategy merge -m "Result: b.txt exists, plan two"
ok "merge commit has 2 parents"       bash -c "[ \$(git rev-list --parents -n1 develop | wc -w) -eq 3 ]"

ok "stacked plan on a task base"      "$P" new feature/three
ok "commit plan three"                bash -c "'$G' add @ack && '$G' commit -m plan-three"
ok "child plan with --base"           "$P" new chore/child --base ack/feature/three
ok "base is recorded"                 bash -c "[ \"\$('$P' base)\" = ack/feature/three ]"
ok "child commit"                     commit_file c.txt
ok "integrate into task base"         "$I" --user-requested --strategy squash -m "Result: c.txt exists, child plan"
ok "back on the base task branch"     bash -c "[ \$(git branch --show-current) = ack/feature/three ]"
no "main is never a base"             "$P" new feature/bad --base main
no "missing base refused"             "$P" new feature/bad2 --base nope

no "archive refused on a task branch" "$P" archive one -m "archive plan one"
ok "prepare an earlier archive on develop" bash -c "git switch -q develop && mkdir -p @ack/plans/archive && : > @ack/plans/archive/20261024.0.earlier.plan.md && git add -A && git commit -qm earlier"
no "archive needs a message"          "$P" archive one --date 2026-10-24
no "short message refused"            "$P" archive one -m short
no "Co-authored-by refused"           "$P" archive one -m "archive one Co-authored-by: x"
no "archive of an unknown plan"       "$P" archive nope -m "archive plan nope"
no "bad archive date refused"         "$P" archive one -m "archive plan one" --date "not a date"
ok "dirty plans refused"              bash -c "echo x >> @ack/plans/one.plan.md; ! '$P' archive one -m 'archive plan one' --date 2026-10-24; r=\$?; git checkout -q -- @ack/plans/one.plan.md; exit \$r"
ok "archive with a free-form date"   "$P" archive one -m "archive plan one" --date "Oct 24, 2026"
ok "archive is committed on develop"  bash -c "[ \"\$(git log -1 --format=%s)\" = 'archive plan one' ] && [ -z \"\$(git status --porcelain)\" ] && [ \$(git branch --show-current) = develop ]"
ok "archived files moved"             bash -c "[ -f @ack/plans/archive/20261024.1.one.plan.md ] && [ ! -f @ack/plans/one.plan.md ] && grep -q '^status: archived' @ack/plans/archive/20261024.1.one.plan.md && grep -q '^archived: ' @ack/plans/archive/20261024.1.one.plan.md"
ok "archive is a single file"         bash -c "[ ! -e @ack/plans/archive/one.decisions.md ] && [ ! -e @ack/plans/one.decisions.md ] && grep -q 'Archived as a single file' @ack/plans/archive/20261024.1.one.plan.md && grep -q 'Merged from one.decisions.md' @ack/plans/archive/20261024.1.one.plan.md"
ok "list ignores the archive"         bash -c "! '$P' list | grep -qw one"
no "archived plan cannot be archived again" "$P" archive one -m "archive plan one again"

# reindex: two bases archived on the same day and merged into develop leave a duplicate prefix
mkarch() { printf -- '---\nack-plan: 1\nslug: %s\nstatus: archived\narchived: %s\n---\n' "$1" "$2" > "@ack/plans/archive/$3.$1.plan.md"; }
ok "duplicate day prefixes committed" bash -c "$(declare -f mkarch); mkarch aa 2026-10-25T10:00:00 20261025.0; mkarch bb 2026-10-25T09:00:00 20261025.0; echo 'see 20261025.0.aa.plan.md and 20261025.0.bb.plan.md' > @ack/note.md; git add -A && git commit -qm dup"
ok "check warns about duplicates"     bash -c "'$P' check | grep -q 'archive prefix 20261025.0.'"
ok "reindex"                          "$P" reindex
ok "earliest keeps its name"          bash -c "[ -f @ack/plans/archive/20261025.0.bb.plan.md ] && [ -f @ack/plans/archive/20261025.1.aa.plan.md ] && [ ! -e @ack/plans/archive/20261025.0.aa.plan.md ]"
ok "references rewritten"             bash -c "grep -q '20261025.1.aa.plan.md' @ack/note.md && grep -q '20261025.0.bb.plan.md' @ack/note.md"
ok "reindex committed, tree clean"    bash -c "[ \"\$(git log -1 --format=%s)\" = 'Reindex archived plans (unique daily indexes)' ] && [ -z \"\$(git status --porcelain)\" ] && ! '$P' check | grep -q 'archive prefix'"
ok "reindex is a no-op when unique"   bash -c "'$P' reindex | grep -q nothing"
no "reindex refused on a task branch" bash -c "git switch -q -c feature/ri-x && '$P' reindex; r=\$?; git switch -q develop; git branch -q -D feature/ri-x; exit \$r"
ok "branch with a colliding archive"  bash -c "$(declare -f mkarch); '$P' new feature/ri >/dev/null && mkarch cc 2026-10-25T12:00:00 20261025.0 && '$G' add @ack && '$G' commit -m cc"
ok "integrate reindexes automatically" bash -c "'$I' --user-requested -m 'Result: archive cc added, plan ri' && [ -f @ack/plans/archive/20261025.2.cc.plan.md ] && ! '$P' check | grep -q 'archive prefix' && [ -z \"\$(git status --porcelain)\" ]"

# conflict flow: plan pb integrates first, plan pa then conflicts on the same file
edit() { echo "$2" > "$1"; "$G" add "$1" @ack && "$G" commit -m "edit $1"; }
ok "plan pa edits shared.txt"         bash -c "'$P' new feature/pa >/dev/null && echo A > shared.txt && '$G' add . && '$G' commit -m pa"
ok "plan pb edits shared.txt"         bash -c "git switch -q develop && '$P' new feature/pb >/dev/null && echo B > shared.txt && '$G' add . && '$G' commit -m pb"
ok "integrate pb"                     "$I" --user-requested -m "Result: shared.txt is B, plan pb"
dev_head="$(git rev-parse develop)"
no "pa integrate conflicts"           bash -c "git switch -q ack/feature/pa && '$I' --user-requested -m 'Result: shared.txt is A, plan pa'"
ok "base untouched, still on pa"      bash -c "[ \$(git rev-parse develop) = $dev_head ] && [ \$(git branch --show-current) = ack/feature/pa ] && [ -z \"\$(git status --porcelain)\" ]"
ok "pa plan not marked done"          bash -c "! grep -q '^status: done' @ack/plans/pa.plan.md"
no "sync reports conflict"            "$G" sync
ok "merge left in progress"           bash -c "[ -e \$(git rev-parse --git-path MERGE_HEAD) ]"
ok "sync --abort"                     "$G" sync --abort
ok "abort cleared the merge"          bash -c "[ ! -e \$(git rev-parse --git-path MERGE_HEAD) ] && [ -z \"\$(git status --porcelain)\" ]"
no "sync --abort without a merge"     "$G" sync --abort
no "sync refused on develop"          bash -c "git switch -q develop && '$G' sync"
no "sync refused on dirty tree"       bash -c "git switch -q ack/feature/pa && echo x > dirty.txt && '$G' sync"
ok "clean up dirty file"              rm -f dirty.txt
"$G" sync >/dev/null 2>&1
ok "resolve and commit the merge"     bash -c "echo AB > shared.txt && '$G' add shared.txt && '$G' commit -m 'merge develop into pa'"
ok "merge finished"                   bash -c "[ ! -e \$(git rev-parse --git-path MERGE_HEAD) ] && [ \$(git rev-list --parents -n1 HEAD | wc -w) -eq 3 ]"
ok "integrate pa after sync"          "$I" --user-requested -m "Result: shared.txt is AB, plan pa"
ok "develop has the resolved file"    bash -c "[ \"\$(cat shared.txt)\" = AB ] && [ \$(git branch --show-current) = develop ]"
ok "clean sync is a no-op"            bash -c "'$P' new feature/pe >/dev/null && '$G' add @ack && '$G' commit -m pe && '$G' sync"

# legacy branch (un-prefixed, made with plain git) is still a task branch for sync and ack-plan
ok "legacy branch created with git"   bash -c "git switch -q -c chore/legacy && '$P' new chore/legacy >/dev/null && '$G' add @ack && '$G' commit -m legacy-plan && [ \$(git branch --show-current) = chore/legacy ]"
ok "ack-plan show on a legacy branch" bash -c "'$P' show | grep -q '^status: draft'"
ok "ack-git sync accepts a legacy branch" "$G" sync
ok "back to develop from legacy"      bash -c "git switch -q develop && [ \$(git branch --show-current) = develop ]"

# Main branch detection: a project whose main branch is `master`, recorded by ack-link, is never a base or target.
m="$(mktemp -d)"; trap 'rm -rf "$s" "$m"' EXIT
cd "$m"
git init -q -b trunk2 && git config user.email t@t && git config user.name t
mkdir @ack && echo x > @ack/bootstrap-done && git add . && git commit -qm init && git branch -q develop && git branch -q -m trunk2 master
M="$kit/tools/ack-main-branch"
ok "ack-link detects master"          bash -c "'$kit/bin/ack-link' </dev/null && grep -q '^mainbranch=master' .ack/kit.lock"
ok "helper reads the lock"            bash -c "[ \$('$M') = master ]"
ok "config overrides the lock"        bash -c "git config ack.mainBranch release && [ \$('$M') = release ] && git config --unset ack.mainBranch"
ok "recorded value survives re-link"  bash -c "git branch -q main2 && '$kit/bin/ack-link' </dev/null >/dev/null && grep -q '^mainbranch=master' .ack/kit.lock"
no "master is not a base branch"      "$P" new feature/m --base master
ok "recorded custom name is protected" bash -c "git config ack.mainBranch release && '$M' --is release && ! '$M' --is develop"
git config --unset ack.mainBranch

# sidecar guard (*.import / *.uid): pure moves and orphaned sidecar deletions pass; edits and stray deletions are refused
mkdir "$s/side" && cd "$s/side"
git init -q -b develop && git config user.email t@t && git config user.name t
mkdir -p @ack old/sub && echo x > @ack/bootstrap-done
printf 'extends Node\n' > old/a.gd; printf 'uid://a1\n' > old/a.gd.uid
printf 'png\n' > old/sub/b.png; printf '[remap]\nuid="uid://b2"\n' > old/sub/b.png.import
printf 'config_version=5\n' > project.godot
git add . && git commit -qm init && git checkout -qb fix/side
ok "move script with its .uid (R100)"  bash -c "mkdir -p new && git mv old/a.gd new/a.gd && git mv old/a.gd.uid new/a.gd.uid && git add -A && '$G' commit -m t"
ok "delete asset and its .import"      bash -c "git rm -q old/sub/b.png old/sub/b.png.import && '$G' commit -m t"
printf 'uid://zz\n' > new/a.gd.uid
no "edited .uid is refused"            bash -c "git add -A && '$G' commit -m t"
git checkout -q -- . && git reset -q --hard
no "delete .uid, script stays"         bash -c "git rm -q new/a.gd.uid && '$G' commit -m t"
git reset -q --hard
printf 'config_version=5\n[rendering]\nx=1\n' > project.godot
ok "project.godot: any setting passes"   bash -c "git add -A && '$G' commit -m t"
printf 'config_version=5\n\n[autoload]\n\nG="*res://g.gd"\n\n[input]\n\njump={\n"deadzone": 0.2,\n"events": []\n}\n' > project.godot
ok "project.godot: input/autoload pass"  bash -c "git add -A && '$G' commit -m t"
printf 'config_version=5\n\n[autoload]\n\nG="*res://g.gd"\n' > project.godot
ok "project.godot: input removal passes (-a)" bash -c "'$G' commit -a -m t"
git rm -q project.godot
no "project.godot: deletion refused"     bash -c "'$G' commit -m t"
git reset -q --hard
git config ack.projectSettings readonly
printf 'config_version=5\n\n[autoload]\n\nH="*res://h.gd"\n' > project.godot
no "project.godot: readonly mode refuses" bash -c "git add -A && '$G' commit -m t"
git reset -q --hard; git config --unset ack.projectSettings
printf '[preset.0]\n\nname="Web"\nplatform="Web"\n' > export_presets.cfg
ok "export_presets.cfg: new preset passes" bash -c "git add -A && '$G' commit -m t"
printf '[preset.0]\n\nname="Web"\nplatform="Web"\n\n[preset.0.options]\n\nkeystore/release_password="hunter2"\n' > export_presets.cfg
no "export_presets.cfg: secret refused"   bash -c "git add -A && '$G' commit -m t"
git reset -q --hard
mkdir -p .godot && echo x > .godot/cache
no ".godot/ change is refused"         bash -c "git add -f .godot/cache && '$G' commit -m t"
git reset -q --hard; rm -rf .godot
ok "added .uid passes"                 bash -c "echo 'extends Node' > new/c.gd && echo uid://c3 > new/c.gd.uid && git add -A && '$G' commit -m t"
git checkout -q develop && git branch -q -D fix/side
# integrate applies the same rule
mk() { git checkout -q develop && git checkout -q -b "$1"; }
mk fix/im-orphan && git rm -q old/a.gd old/a.gd.uid && git commit -qm orphan
ok "integrate: orphaned .uid deletion" "$I" --user-requested -m "Result: old/a.gd removed with its uid"
mk fix/im-stray && git rm -q old/sub/b.png.import && git commit -qm stray
no "integrate: stray .import deletion refused" "$I" --user-requested -m "Result: stray import deleted"
ok "integrate: --allow-sidecar-deletes accepts it" "$I" --user-requested --allow-sidecar-deletes -m "Result: stray import deleted"
git checkout -q develop && printf 'png\n' > old/c.png && printf '[remap]\nuid="uid://c3"\n' > old/c.png.import && git add -A && git commit -qm c
mk fix/im-edit && printf '[remap]\nuid="uid://zz"\n' > old/c.png.import && git commit -qam edit
no "integrate: edited .import refused" "$I" --user-requested -m "Result: import edited"
no "integrate: edited .import refused even with flag" "$I" --user-requested --allow-sidecar-deletes -m "Result: import edited"
mk fix/im-proj && git rm -q project.godot && git commit -qm proj
no "integrate: project.godot deletion refused" "$I" --user-requested -m "Result: project settings removed"
git checkout -q develop && git branch -q -D fix/im-proj
mk fix/im-set && printf 'config_version=5\n\n[display]\n\nwindow/size/viewport_width=640\n' > project.godot && git commit -qam set
ok "integrate: project setting passes"   "$I" --user-requested -m "Result: viewport width set to 640"
mk fix/im-input && printf 'config_version=5\n\n[input]\n\njump={\n"deadzone": 0.2,\n"events": []\n}\n' > project.godot && git commit -qam input
ok "integrate: input map change passes" "$I" --user-requested -m "Result: jump action added to the input map"
git checkout -q develop
cd "$s"

ok "existing branch is adopted"       bash -c "cd '$s' && git switch -q develop && '$G' branch feature/adopt >/dev/null && git switch -q develop && '$P' new feature/adopt && [ \$(git branch --show-current) = ack/feature/adopt ] && [ -f @ack/plans/adopt.plan.md ]"
ok "adopt refuses tracked changes"    bash -c "cd '$s' && '$G' branch feature/adopt2 >/dev/null && git switch -q develop && echo dirty >> @ack/bootstrap-done && ! '$P' new feature/adopt2 2>&1 | grep -q adopting && '$P' new feature/adopt2 2>&1 | grep -q 'commit or stash'; r=\$?; git checkout -q -- @ack/bootstrap-done; git switch -q ack/feature/adopt; exit \$r"
ok "check warns on a template plan"   bash -c "'$P' check | grep -q 'placeholders' && '$P' check | grep -q 'step(s)'"
ok "activate warns, does not block"   bash -c "'$P' activate 2>&1 | grep -q '^warn:'"
cat > @ack/plans/adopt.plan.md <<'EOP'
---
ack-plan: 1
slug: adopt
title: "Adopt"
status: active
base: develop
integration: squash
---
# Plan: Adopt
## Goal
Real goal.
## Steps
### 1. One
- Done when: a.
### 2. Two
- Done when: b.
### 3. Three
- Done when: c.
## Checklist
- [ ] 1.
EOP
cat > @ack/plans/adopt.decisions.md <<'EOD'
D1. **Chosen (user, today).** Why.
EOD
ok "good plan has no warnings"        bash -c "[ -z \"\$('$P' check)\" ]"
sed -i.bak 's/^- Done when: b.$//' @ack/plans/adopt.plan.md && rm @ack/plans/adopt.plan.md.bak
ok "missing Done when is flagged"     bash -c "'$P' check | grep -q \"step 2 has no\""

echo
[ $fails -eq 0 ] && echo "plan-test: all passed" || echo "plan-test: $fails failed"
exit $((fails > 0))
