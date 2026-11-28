#!/usr/bin/env bash
# arch-test: architecture topics in a scratch repo (index generation, drift checks, doctor notes).
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
A="$kit/tools/ack-arch"
s="$(mktemp -d)"; trap 'rm -rf "$s"' EXIT
cd "$s"
git init -q -b develop && git config user.email t@t && git config user.name t

fails=0
ok() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "ok    $d"; else echo "FAIL  $d"; fails=$((fails + 1)); fi; }
no() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "FAIL  $d (expected failure)"; fails=$((fails + 1)); else echo "ok    $d"; fi; }
has() { local pat="$1" out; shift; out="$("$@" 2>&1)"; grep -q -- "$pat" <<<"$out"; }

mkdir -p @ack/architecture game/npc
sed 's/{{kit_version}}//' "$kit/templates/ARCHITECTURE.md.tmpl" > @ack/ARCHITECTURE.md
echo "class_name NpcBrain" > game/npc/npc_brain.gd
git add . && git commit -qm init
head_sha="$(git rev-parse --short HEAD)"

ok  "check without topics is fine"        has "nothing to check" "$A" check
ok  "empty index placeholder"             has "No topics yet" "$A" index
cat > @ack/architecture/npc-ai.md <<EOF
---
topic: npc-ai
summary: "NPC decision making"
read-when: "changing how NPCs decide or act"
keywords: [behavior, blackboard]
anchors:
  - game/npc/npc_brain.gd
  - NpcBrain
last-verified: $head_sha
---
# npc-ai
EOF
ok  "index lists the topic"               has "npc-ai" "$A" index
ok  "index --write"                       "$A" index --write
ok  "ARCHITECTURE has the topic line"     grep -q '`npc-ai`' @ack/ARCHITECTURE.md
ok  "index --write is idempotent"         has "up to date" "$A" index --write
ok  "fresh topic: 0 warnings"             has "0 warning" "$A" check

for i in 1 2 3 4 5; do echo "# $i" >> game/npc/npc_brain.gd; git commit -qam "edit $i"; done
ok  "anchor changed a lot: stale?"        has "stale?" "$A" check
ok  "threshold raises the bar"            has "0 warning" "$A" check --threshold 6

git rm -q game/npc/npc_brain.gd && git commit -qm rm
ok  "missing anchor path"                 has "anchor path missing" "$A" check
ok  "missing anchor type"                 has "anchor type not found" "$A" check

echo 'extra' >> @ack/architecture/npc-ai.md
sed -i.bak 's/^summary:.*/summary: "changed"/' @ack/architecture/npc-ai.md && rm @ack/architecture/npc-ai.md.bak
ok  "out-of-date index detected"          has "out of date" "$A" check
no  "bad usage fails"                     "$A" check --bogus
no  "write without markers fails"         bash -c "echo '# x' > @ack/ARCHITECTURE.md; '$A' index --write"

[ "$fails" -eq 0 ] && echo "arch-test: all passed" || { echo "arch-test: $fails failure(s)"; exit 1; }
