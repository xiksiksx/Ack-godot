#!/usr/bin/env bash
# godot-check-test: ack-godot-check against a fake godot executable (no real engine needed): import step,
# changed-file selection, error parsing, baseline (begin/check), SKIP without a binary, test runner detection.
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
C="$kit/tools/ack-godot-check"
s="$(mktemp -d)"; trap 'rm -rf "$s"' EXIT
mkdir -p "$s/bin" "$s/repo"
cat > "$s/bin/godot" <<'FAKE'
#!/usr/bin/env bash
# fake godot: logs its argv, simulates --import, the ACK load check and a GUT run
echo "$*" >> "$FAKE_LOG"
if [[ " $* " == *" --import "* ]]; then
  [ -n "${FAKE_IMPORT_ERR:-}" ] && echo "ERROR: $FAKE_IMPORT_ERR" >&2
  exit 0
fi
if [[ " $* " == *"ack_load_check.gd"* ]]; then
  [ -f .godot/ack/ack_load_check.gd ] || [ -f "${@: -1}" ] || true
  seen=0; n=0; f=0
  for a in "$@"; do
    [ "$seen" = 1 ] || { [ "$a" = "--" ] && seen=1; continue; }
    [ "$a" = "--no-instantiate" ] && continue
    n=$((n + 1))
    case "$a" in
      *bad*) echo "SCRIPT ERROR: Parse Error: Unexpected identifier" >&2; echo "   at: GDScript::reload ($a:3)" >&2; echo "ACK-OK $a" ;;
      *gone*) echo "ACK-FAIL $a did not load"; f=$((f + 1)) ;;
      *) echo "ACK-OK $a" ;;
    esac
  done
  echo "ACK-DONE checked=$n failed=$f"; [ $f -eq 0 ]; exit $?
fi
if [[ " $* " == *"gut_cmdln.gd"* ]]; then echo "tests run"; exit "${FAKE_TEST_RC:-0}"; fi
exit 0
FAKE
chmod +x "$s/bin/godot"
export FAKE_LOG="$s/godot.log"
cd "$s/repo"
git init -q -b develop && git config user.email t@t && git config user.name t
printf 'config_version=5\n' > project.godot; printf '.godot/\n' > .gitignore
printf 'extends Node\n' > a.gd; printf '[gd_scene format=3]\n\n[node name="A" type="Node"]\n' > a.tscn
mkdir -p addons/x && printf 'extends Node\n' > addons/x/x.gd
git add . && git commit -qm init && git checkout -qb ack/feature/x

fails=0
has() { local d="$1" pat="$2" out; shift 2; out="$("$@" 2>&1)"
  if grep -q -- "$pat" <<<"$out"; then echo "ok    $d"; else echo "FAIL  $d"; echo "$out" | sed 's/^/      /' | head -20; fails=$((fails + 1)); fi; }
hasnt() { local d="$1" pat="$2" out; shift 2; out="$("$@" 2>&1)"
  if grep -q -- "$pat" <<<"$out"; then echo "FAIL  $d"; echo "$out" | sed 's/^/      /' | head -20; fails=$((fails + 1)); else echo "ok    $d"; fi; }
rc() { local d="$1" want="$2"; shift 2; "$@" >/dev/null 2>&1; local r=$?
  if [ "$r" = "$want" ]; then echo "ok    $d"; else echo "FAIL  $d (exit $r, want $want)"; fails=$((fails + 1)); fi; }

PATH="/usr/bin:/bin" rc "no binary: SKIP exit 2" 2 env -u GODOT "$C"
has  "no binary: SKIP line"              "^SKIP"                      env -u GODOT PATH=/usr/bin:/bin "$C"
export GODOT="$s/bin/godot"
has  "nothing changed: PASS, 0 files"    "PASS ack-godot-check: 0 file(s) loaded, import" "$C"
: > "$FAKE_LOG"; "$C" >/dev/null
has  "import runs headless"              "^--headless --path .* --import$" cat "$FAKE_LOG"
printf 'extends Node\nvar x := 1\n' > a.gd; printf 'extends Node\n' > new.gd
: > "$FAKE_LOG"
has  "changed + untracked files loaded"  "PASS ack-godot-check: 2 file(s)" "$C"
has  "loader gets res:// paths"          "res://a.gd res://new.gd"   cat "$FAKE_LOG"
rc   "loader copied into .godot/ack"  0  test -f .godot/ack/ack_load_check.gd
printf 'extends Node\n' > bad.gd
has  "parse error fails the gate"        "^FAIL ack-godot-check: 1 new error" "$C"
has  "parse error line printed with at:" "SCRIPT ERROR: Parse Error: Unexpected identifier  at: GDScript::reload (res://bad.gd:3)" "$C"
rc   "fail exits 1"                   1  "$C"
has  "ACK-FAIL counts as error"          "ACK-FAIL res://gone.tscn"  "$C" res://gone.tscn
rm bad.gd
has  "explicit paths"                    "1 file(s) loaded"          "$C" a.tscn
: > "$FAKE_LOG"; "$C" --all --no-import >/dev/null
hasnt "--no-import skips import"         "--import"                  cat "$FAKE_LOG"
hasnt "--all skips addons/"              "addons"                    cat "$FAKE_LOG"
has  "--all loads the project"           "res://a.tscn"              cat "$FAKE_LOG"
"$C" --no-instantiate a.tscn >/dev/null
has  "--no-instantiate passed on"        "-- --no-instantiate res://a.tscn" cat "$FAKE_LOG"

export FAKE_IMPORT_ERR="Cannot open file 'res://old.png'."
has  "import error fails without baseline" "^FAIL"                   "$C"
has  "begin records the baseline"        "baseline B=1"              "$C" begin
has  "baseline error is pre-existing"    "1 pre-existing error"      "$C"
has  "gate passes over the baseline"     "^PASS .*B=1"               "$C"
printf 'extends Node\n' > bad.gd
has  "new error still fails"             "^FAIL ack-godot-check: 1 new" "$C"
rm bad.gd; unset FAKE_IMPORT_ERR; rm .ack/godot-baseline.txt 2>/dev/null; rm -f "$(git rev-parse --show-toplevel)/.ack/godot-baseline.txt"

has  "--tests without a runner: note"    "no GUT or gdUnit4"         "$C" --tests
mkdir -p addons/gut && : > addons/gut/gut_cmdln.gd
has  "--tests runs GUT"                  "PASS .*tests"              "$C" --tests
FAKE_TEST_RC=1 has "failing tests fail the gate" "tests failed"     "$C" --tests

[ "$fails" -eq 0 ] && echo "godot-check-test: all passed" || { echo "godot-check-test: $fails failed"; exit 1; }
