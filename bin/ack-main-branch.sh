# Sourced by bin/ack-link and bin/ack-install (user-run; not linked into projects).
# detect_main_branch: print the project's main branch name. Order: git config ack.mainBranch > mainbranch= in
# .ack/kit.lock > origin/HEAD > `ls-remote --symref` > the only existing of main/master/trunk > init.defaultBranch
# (if it exists) > prompt (interactive, only when commits exist) > main.
detect_main_branch() {
  local v c found=() have_commits=0 to=()
  command -v timeout >/dev/null 2>&1 && to=(timeout 5)
  v="$(git config --get ack.mainBranch 2>/dev/null || true)"; [ -n "$v" ] && { echo "$v"; return; }
  v="$(sed -n 's/^mainbranch=//p' .ack/kit.lock 2>/dev/null | head -n1 || true)"; [ -n "$v" ] && { echo "$v"; return; }
  v="$(git symbolic-ref --short -q refs/remotes/origin/HEAD 2>/dev/null || true)"
  v="${v#origin/}"; [ -n "$v" ] && { echo "$v"; return; }
  if git remote get-url origin >/dev/null 2>&1; then
    v="$(${to[@]+"${to[@]}"} git ls-remote --symref origin HEAD 2>/dev/null | sed -n 's|^ref: refs/heads/\([^[:space:]]*\)[[:space:]]*HEAD$|\1|p' | head -n1 || true)"
    [ -n "$v" ] && { echo "$v"; return; }
  fi
  for c in main master trunk; do
    git show-ref --verify -q "refs/heads/$c" && found+=("$c")
  done
  [ ${#found[@]} -eq 1 ] && { echo "${found[0]}"; return; }
  v="$(git config --get init.defaultBranch 2>/dev/null || true)"
  if [ -n "$v" ] && git show-ref --verify -q "refs/heads/$v"; then echo "$v"; return; fi
  git rev-parse --verify -q HEAD >/dev/null 2>&1 && have_commits=1
  if [ "$have_commits" = 1 ] && [ -t 0 ] && [ -t 2 ]; then
    read -r -p "ack: which branch is the project's main branch (never a base or target)? [main] " v </dev/tty >&2 || true
    echo "${v:-main}"; return
  fi
  echo "${v:-main}"
}
