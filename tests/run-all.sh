#!/usr/bin/env bash
# run-all: the kit's verification gate (see CLAUDE.md). Prints one line per suite and a summary.
set -uo pipefail
kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$kit"
failed=0
for t in agents guard plan arch review-diff worktree install godot-tools godot-check project-settings; do
  if out="$(bash "tests/$t-test.sh" 2>&1)"; then echo "PASS  $t"; else echo "FAIL  $t"; echo "$out" | grep -v '^ok' | sed 's/^/      /'; failed=$((failed + 1)); fi
done
bash -n tools/ack-git tools/ack-integrate tools/ack-main-branch tools/ack-doctor bin/ack-install bin/ack-link bin/ack-update bin/ack-doctor bin/ack-main-branch.sh tests/*.sh \
  || { echo "FAIL  bash -n"; failed=$((failed + 1)); }
python3 -m py_compile tools/ack-plan tools/ack-arch tools/ack-godot-check tools/ack-scene-check tools/ack-scene-tree tools/ack-godot-refs \
  tools/ack-editor-refs tools/ack-project-settings tools/ack-export tools/ack_godot.py hooks/*.py bin/ack-settings.py || { echo "FAIL  py_compile"; failed=$((failed + 1)); }
find tools hooks bin -name __pycache__ -prune -exec rm -rf {} + 2>/dev/null
[ "$failed" -eq 0 ] && echo "all suites passed" || { echo "$failed suite(s) failed"; exit 1; }
