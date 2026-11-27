#!/usr/bin/env bash
# review-diff-test: ack-git review-diff code-only default, --all, --paths, stat and size warning in a scratch repo.
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
G="$kit/tools/ack-git"
s="$(mktemp -d)"; trap 'rm -rf "$s"' EXIT
cd "$s"
git init -q -b develop && git config user.email t@t && git config user.name t
mkdir @ack game && echo x > @ack/bootstrap-done && git add . && git commit -qm init
"$G" branch feature/rd >/dev/null 2>&1 || { echo "FAIL  cannot create task branch"; exit 1; }

echo 'extends Node' > game/a.gd
printf '[gd_scene format=3]\n' > game/b.tscn
printf 'uid://x\n' > game/a.gd.uid
"$G" add game >/dev/null && "$G" commit -m "add files" >/dev/null || { echo "FAIL  commit"; exit 1; }

fails=0
chk() { # <desc> <condition command...>
  local d="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "ok    $d"; else echo "FAIL  $d"; fails=$((fails + 1)); fi
}

out="$("$G" review-diff 2>&1)"; f="$(echo "$out" | sed -n 's/^diff-file: //p')"
chk "--no-pager before the command is accepted" "$G" --no-pager status
chk "default patch has the .gd"          grep -q 'game/a.gd' "$f"
chk "default patch omits .tscn"         bash -c "! grep -q 'b.tscn' '$f'"
chk "default patch omits .uid"          bash -c "! grep -q 'a.gd.uid' '$f'"
chk "stat lists the excluded asset"      grep -q 'b.tscn' <<<"$out"
chk "prints size"                        grep -q '^size: ' <<<"$out"
chk "prints the exclusion note"          grep -q 'excluded from the patch' <<<"$out"

out="$("$G" review-diff --all 2>&1)"; f="$(echo "$out" | sed -n 's/^diff-file: //p')"
chk "--all patch has the .tscn"         grep -q 'b.tscn' "$f"
chk "--all patch has the .gd"            grep -q 'game/a.gd' "$f"

out="$("$G" review-diff --paths game/b.tscn 2>&1)"; f="$(echo "$out" | sed -n 's/^diff-file: //p')"
chk "--paths patch has only the asset"   bash -c "grep -q 'b.tscn' '$f' && ! grep -q 'game/a.gd ' '$f'"

head -c 70000 /dev/urandom | base64 > game/big.gd
"$G" add game >/dev/null && "$G" commit -m "big" >/dev/null
chk "warns above 60 KB"                  bash -c "'$G' review-diff 2>&1 | grep -q 'WARNING: patch is over 60 KB'"
chk "unknown option refused"             bash -c "! '$G' review-diff --bogus"
chk "--clean removes the dir"            bash -c "'$G' review-diff --clean && [ ! -d .ack/review ]"

if [[ $fails -eq 0 ]]; then echo "review-diff-test: all passed"; else echo "review-diff-test: $fails failed"; exit 1; fi
