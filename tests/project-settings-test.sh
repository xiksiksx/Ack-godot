#!/usr/bin/env bash
# project-settings-test: ack-project-settings (input map, autoloads, main scene, layers, check-change) and ack-export
# (presets, templates, headless export against a fake godot executable). No real engine needed.
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
S="$kit/tools/ack-project-settings"; E="$kit/tools/ack-export"
s="$(mktemp -d)"; trap 'rm -rf "$s"' EXIT
fails=0
ok()    { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "ok    $d"; else echo "FAIL  $d"; fails=$((fails + 1)); fi; }
no()    { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "FAIL  $d (should fail)"; fails=$((fails + 1)); else echo "ok    $d"; fi; }
has()   { local d="$1" pat="$2" out; shift 2; out="$("$@" 2>&1)"
  if grep -qE -- "$pat" <<<"$out"; then echo "ok    $d"; else echo "FAIL  $d"; echo "$out" | sed 's/^/      /' | head -20; fails=$((fails + 1)); fi; }

mkdir -p "$s/repo" && cd "$s/repo"
git init -q -b develop && git config user.email t@t && git config user.name t
cat > project.godot <<'EOF'
; Engine configuration file.

config_version=5

[application]

config/name="Space Game"
config/features=PackedStringArray("4.4", "GL Compatibility")

[rendering]

renderer/rendering_method="gl_compatibility"
EOF
printf 'extends Node\n' > game.gd; printf '[gd_scene format=3]\n\n[node name="Main" type="Node2D"]\n' > main.tscn
printf '.godot/\n/build/\n' > .gitignore
git add . && git commit -qm init
orig="$(cat project.godot)"

# input map
ok  "input add creates an action"        "$S" input add move_left key:A key:Left joyaxis:lx-
has "physical keycode for key:A"         '"physical_keycode":65,'            cat project.godot
has "Left arrow = KEY_LEFT"              '"physical_keycode":4194319,'       cat project.godot
has "joy axis value"                     '"axis":0,"axis_value":-1.0'        cat project.godot
has "duplicates skipped"                 'added joy:dpad_left$'              "$S" input add move_left key:a joy:dpad_left
has "list shows events"                  '^move_left  deadzone=0.2  key:A key:left joyaxis:lx- joy:dpad_left$' "$S" input list
ok  "deadzone update"                    "$S" input add move_left --deadzone 0.35 key:A
has "deadzone written"                   '"deadzone": 0.35,'                 cat project.godot
ok  "second action"                      "$S" input add fire key:Space mouse:left joy:a
has "section order kept (input before rendering)" '^\[input\]' bash -c "grep -E '^\[' project.godot | sed -n 2p"
has "untouched lines byte-exact"         'renderer/rendering_method="gl_compatibility"' cat project.godot
ok  "remove one event"                   "$S" input remove fire mouse:left
has "event gone"                         '^fire  deadzone=0.2  key:space joy:a$' "$S" input list
ok  "remove action"                      "$S" input remove fire
no  "remove missing action fails"        "$S" input remove fire
no  "bad action name"                    "$S" input add "move left" key:A
no  "unknown key"                        "$S" input add jump key:NotAKey
no  "unknown event kind"                 "$S" input add jump pad:1
# autoload, main scene, layers
ok  "autoload add"                       "$S" autoload add GameState res://game.gd
has "autoload line"                      '^GameState="\*res://game.gd"$'     cat project.godot
no  "autoload of a missing file"         "$S" autoload add Nope res://nope.gd
ok  "main scene"                         "$S" main-scene main.tscn
has "main scene line under [application]" 'run/main_scene="res://main.tscn"' cat project.godot
no  "main scene must be a scene"         "$S" main-scene game.gd
ok  "layer name"                         "$S" layer 2d_physics 1 player
has "layer line"                         '^2d_physics/layer_1="player"$'     cat project.godot
ok  "autoload remove"                    "$S" autoload remove GameState
# round trip: removing everything added restores the original text (apart from what Godot would keep)
"$S" input remove move_left >/dev/null; "$S" layer 2d_physics 1 x >/dev/null
python3 - "$kit/tools" <<'PY' || { echo "FAIL  round trip"; fails=$((fails + 1)); }
import sys; sys.path.insert(0, sys.argv[1]); import ack_godot as g
t = open("project.godot").read(); assert g.Cfg(t).text() == t
PY
# check-change
git checkout -q -- project.godot
"$S" input add jump key:Space >/dev/null; git add project.godot
ok  "check-change accepts input"         "$S" check-change project.godot HEAD --cached
sed -i 's/gl_compatibility"$/forward_plus"/' project.godot; git add project.godot
ok  "check-change accepts any setting"   "$S" check-change project.godot HEAD --cached
git config ack.projectSettings readonly
has "check-change refuses when locked"   'readonly'                          "$S" check-change project.godot HEAD --cached
git config --unset ack.projectSettings
git checkout -q HEAD -- project.godot
git config ack.projectSettings readonly
no  "readonly: input add refused"        "$S" input add jump key:Space
no  "readonly: export add refused"       "$E" add web
git config --unset ack.projectSettings

# export presets
has "list without presets"               'no export_presets.cfg'              "$E" list
has "add windows"                        "preset 'Windows Desktop' .* build/windows/Space_Game.exe" "$E" add windows
has "add web"                            'build/web/index.html'               "$E" add web
no  "duplicate preset name"              "$E" add windows
ok  "second windows preset (other name)" "$E" add windows --name "Windows Debug" --path build/windows/dbg.exe
has "only first preset per platform runnable" '^runnable=false$'             sed -n '/^\[preset.2\]/,/^\[preset.2.options\]/p' export_presets.cfg
has "embed_pck for desktop"              '^binary_format/embed_pck=true$'     cat export_presets.cfg
has "list"                               '^1  Web +Web +build/web/index.html$' "$E" list
no  "absolute path refused"              "$E" add linux --path /tmp/x
has "macos sets import_etc2_astc"        'import_etc2_astc=true'              "$E" add macos
has "macos bundle id default"            '^application/bundle_identifier="com.example.spacegame"$' cat export_presets.cfg
has "etc2 key passes check-change"       '^ok$' bash -c "git add project.godot && '$S' check-change project.godot HEAD --cached && echo ok"
git checkout -q HEAD -- project.godot
ok  "check-change: presets without secrets" bash -c "git add export_presets.cfg && '$S' check-change export_presets.cfg HEAD --cached"

# run with a fake godot
mkdir -p "$s/bin" "$s/data/godot/export_templates/4.4.1.stable"
cat > "$s/bin/godot" <<'FAKE'
#!/usr/bin/env bash
echo "$*" >> "$FAKE_LOG"
[ "$1" = "--version" ] && { echo "4.4.1.stable.official.49a5bc7b6"; exit 0; }
for ((i = 1; i <= $#; i++)); do
  if [[ "${!i}" == --export-release || "${!i}" == --export-debug ]]; then
    j=$((i + 1)); k=$((i + 2)); name="${!j}"; out="${!k}"
    [ "$name" = "Web" ] && { printf 'ERROR: Cannot export project with preset "Web" due to configuration errors:\nInvalid bundle identifier: Identifier is missing.\n\n   at: x\n' >&2; exit 1; }
    echo binary > "$out"; exit 0
  fi
done
exit 0
FAKE
chmod +x "$s/bin/godot"
export FAKE_LOG="$s/godot.log" XDG_DATA_HOME="$s/data"
no  "no godot: run is SKIP"              env -u GODOT PATH=/usr/bin:/bin "$E" run all
has "no godot: SKIP line"                '^SKIP ack-export'                   env -u GODOT PATH=/usr/bin:/bin "$E" run all
export GODOT="$s/bin/godot"
has "templates found"                    '^ok  export templates 4.4.1.stable' "$E" templates
has "export PASS"                        '^PASS ack-export Windows Desktop .*build/windows/Space_Game.exe' "$E" run "Windows Desktop"
has "headless export-release command"    '^--headless --path .* --export-release Windows Desktop .*/build/windows/Space_Game.exe$' tail -n1 "$FAKE_LOG"
ok  "output written"                     test -f build/windows/Space_Game.exe
ok  "build/.gdignore written"            test -f build/.gdignore
has "--debug uses export-debug"          'PASS'                               "$E" run "Windows Debug" --debug
has "debug command"                      '--export-debug Windows Debug'       tail -n1 "$FAKE_LOG"
has "export FAIL shows the error"        '^  ERROR: Cannot export project with preset "Web"' "$E" run Web
has "export FAIL shows the reason line"  '^    Invalid bundle identifier' "$E" run Web
no  "run all fails when one fails"       "$E" run all
printf '.godot/\n' > .gitignore
has "output must be git-ignored"         'not git-ignored'                    "$E" run "Windows Desktop"
rm -rf "$s/data/godot/export_templates/4.4.1.stable"
has "templates missing: user step"       'Manage Export Templates'            "$E" templates

[ $fails -eq 0 ] && echo "project-settings-test: all passed" || { echo "project-settings-test: $fails failure(s)"; exit 1; }
