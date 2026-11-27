#!/usr/bin/env bash
# agents-test: agent, skill and rule files are well-formed for Claude Code: frontmatter keys, model aliases,
# leaf workers without the Agent tool, read-only agents without Edit/Write, skills named after their directory,
# no leftovers from the Unity kit, and every kit tool referenced in docs exists.
set -uo pipefail

kit="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$kit"
fails=0
bad() { echo "FAIL  $*"; fails=$((fails + 1)); }
fm() { sed -n '1{/^---$/!q}; 2,/^---$/p' "$1" | sed '$d'; }   # frontmatter body
key() { fm "$1" | sed -n "s/^$2: *//p" | head -n1; }

for f in agents/ack-*.md; do
  n="$(basename "$f" .md)"
  [ "$(key "$f" name)" = "$n" ] || bad "$f: name must be $n"
  [ -n "$(key "$f" description)" ] || bad "$f: description missing"
  case "$(key "$f" model)" in haiku|sonnet|opus|inherit) ;; *) bad "$f: model must be an alias (haiku|sonnet|opus|inherit)";; esac
  tools="$(key "$f" tools)"
  if [ "$n" != ack-orchestrator ]; then
    [ -n "$tools" ] || bad "$f: leaf workers need an explicit tools list"
    case ",$tools," in *Agent*|*Task*) bad "$f: leaf worker must not have Agent/Task";; esac
    grep -q "Leaf worker" "$f" || bad "$f: missing the leaf-worker rule"
  fi
  case "$n" in ack-explorer|ack-reviewer|ack-architect)
    case "$tools" in *Edit*|*Write*) bad "$f: read-only agent has Edit/Write";; esac ;;
  esac
  grep -q "Project extension: .*@ack/local/agents/$n.md" "$f" || bad "$f: missing project extension line"
done
[ "$(key agents/ack-reviewer.md model)" = haiku ] || bad "ack-reviewer should run on the cheap model"

for d in skills/ack-*; do
  [ -f "$d/SKILL.md" ] || { bad "$d: no SKILL.md"; continue; }
  [ "$(key "$d/SKILL.md" name)" = "$(basename "$d")" ] || bad "$d: name must match the directory"
  [ -n "$(key "$d/SKILL.md" description)" ] || bad "$d: description missing"
done
for f in rules/ack-*.md; do
  [ "$f" = rules/ack-safety.md ] && continue
  fm "$f" | grep -q '^paths:' || bad "$f: path-scoped rule needs paths:"
done

leftovers="$(grep -rn -i -E 'unity|\.github/|copilot|ask_user|\.meta\b|prefab|asmdef|AGENTS\.md' agents skills rules templates hooks tools \
  | grep -v -E 'AGENTS\.md`, `@ack|`CLAUDE\.md`, `AGENTS\.md`|(claude\|copilot)|Claude/Copilot|copilot\*' || true)"
[ -z "$leftovers" ] || bad "Unity/Copilot leftovers:"$'\n'"$leftovers"

for t in $(grep -rhoE '\.claude/ack/tools/ack-[a-z-]+' agents skills rules templates tools hooks | sort -u); do
  [ -e "tools/${t##*/}" ] || bad "referenced tool missing: $t"
done

[ "$fails" -eq 0 ] && echo "agents-test: all passed" || { echo "agents-test: $fails failed"; exit 1; }
