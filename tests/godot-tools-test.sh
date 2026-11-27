#!/usr/bin/env bash
# godot-tools-test: offline Godot tools (ack-scene-tree, ack-scene-check, ack-godot-refs, ack-editor-refs) on the
# fixture project in a scratch repo.
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
T="$kit/tools"
s="$(mktemp -d)"; trap 'rm -rf "$s"' EXIT
cp -R "$kit/tests/fixtures/project/." "$s/"
cd "$s"
git init -q -b develop && git config user.email t@t && git config user.name t && git add . && git commit -qm init

fails=0
has() { local d="$1" pat="$2" out; shift 2; out="$("$@" 2>&1)"
  if grep -q -- "$pat" <<<"$out"; then echo "ok    $d"; else echo "FAIL  $d"; echo "$out" | sed 's/^/      /' | head -20; fails=$((fails + 1)); fi; }
hasnt() { local d="$1" pat="$2" out; shift 2; out="$("$@" 2>&1)"
  if grep -q -- "$pat" <<<"$out"; then echo "FAIL  $d"; echo "$out" | sed 's/^/      /' | head -20; fails=$((fails + 1)); else echo "ok    $d"; fi; }
rc() { local d="$1" want="$2"; shift 2; "$@" >/dev/null 2>&1; local r=$?
  if [ "$r" = "$want" ]; then echo "ok    $d"; else echo "FAIL  $d (exit $r, want $want)"; fails=$((fails + 1)); fi; }

has   "tree: root and children"          "^Main \[Node2D\]"                   "$T/ack-scene-tree" main.tscn
has   "tree: instance shown"             "Player \[(instance), instance=res://player/player.tscn\]" "$T/ack-scene-tree" main.tscn
has   "tree: grandchild indented"        "^    Score \[Label\]"                "$T/ack-scene-tree" main.tscn
has   "tree: script resolved"            "script=res://player/player.gd"      "$T/ack-scene-tree" player/player.tscn
has   "tree: groups"                     'groups=\["players"\]'               "$T/ack-scene-tree" player/player.tscn
has   "tree: res:// argument"            "^Player \[CharacterBody2D"          "$T/ack-scene-tree" res://player/player.tscn
has   "tree --has over a dir"            "player.tscn: Camera (Camera2D)"     "$T/ack-scene-tree" . --has Camera2D
has   "tree --paths"                     "^HUD/Score$"                        "$T/ack-scene-tree" main.tscn --paths

has   "check: good files pass"           "^PASS"                              "$T/ack-scene-check" main.tscn player
rc    "check: good files exit 0"  0                                           "$T/ack-scene-check" main.tscn player
has   "check: missing ext path"          "res://enemy/missing.gd does not exist" "$T/ack-scene-check" enemy/broken.tscn
has   "check: undeclared SubResource"    'SubResource("PhysicsMaterial_x") is not declared' "$T/ack-scene-check" enemy/broken.tscn
has   "check: missing parent"            'parent "Body" does not exist'       "$T/ack-scene-check" enemy/broken.tscn
has   "check: two roots"                 "2 root nodes"                       "$T/ack-scene-check" enemy/broken.tscn
has   "check: connection end missing"    'connection from node "Nope"'        "$T/ack-scene-check" enemy/broken.tscn
rc    "check: broken file exits 1" 1                                          "$T/ack-scene-check" enemy/broken.tscn
sed -i.bak 's|uid://bplayer0001|uid://bwrong0001|' player/player.tscn && rm player/player.tscn.bak
has   "check: uid drift is a warning"    "^warn: .*uid://bwrong0001 differs"  "$T/ack-scene-check" player/player.tscn
git checkout -q -- player/player.tscn
printf '\n[node name="Extra" type="Node" parent="Missing"]\n' >> main.tscn
has   "check --changed sees the edit"    'parent "Missing" does not exist'    "$T/ack-scene-check" --changed --base develop
hasnt "check --changed skips untouched"  "broken.tscn"                        "$T/ack-scene-check" --changed --base develop
git checkout -q -- main.tscn

has   "refs: by path"                    "^main.tscn  (1)"                    "$T/ack-godot-refs" res://player/player.tscn
has   "refs: script by file path"        "player/player.tscn  (1)"            "$T/ack-godot-refs" player/player.gd
has   "refs: by uid"                     "main.tscn"                          "$T/ack-godot-refs" uid://bplayerscn1
has   "refs: preload relative"           "player/player.gd  (1)"              "$T/ack-godot-refs" player/bullet.tscn
has   "refs: autoload in project.godot"  "project.godot  (1)"                 "$T/ack-godot-refs" res://game.gd
has   "refs: --context shows the line"   "main.tscn:3: \[ext_resource"        "$T/ack-godot-refs" res://player/player.tscn --context
has   "refs: main scene by uid"          "project.godot  (1)"                 "$T/ack-godot-refs" main.tscn

has   "editor-refs: unguarded hit"       "enemy/leaky.gd:5:"                  "$T/ack-editor-refs"
hasnt "editor-refs: guarded is a note"   "^[^n].*ui/hud.gd"                   "$T/ack-editor-refs"
has   "editor-refs: guarded noted"       "note (guarded by is_editor_hint).*ui/hud.gd" "$T/ack-editor-refs"
hasnt "editor-refs: addons skipped"      "addons/tool"                        "$T/ack-editor-refs"
rc    "editor-refs: fails on a hit" 1                                         "$T/ack-editor-refs"
rc    "editor-refs: clean dir passes" 0                                       "$T/ack-editor-refs" player

[ "$fails" -eq 0 ] && echo "godot-tools-test: all passed" || { echo "godot-tools-test: $fails failed"; exit 1; }
