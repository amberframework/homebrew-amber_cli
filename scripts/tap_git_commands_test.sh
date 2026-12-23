#!/usr/bin/env bash
# Boundary cases of require_only_recovery_git_commands.
set -euo pipefail
. "$(dirname "$0")/tap_git_commands.sh"
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT

compiler='git -C "$(brew --repo crimson-knight/agent-crystal)" checkout main'
cli='git -C "$(brew --repo amberframework/amber_cli)" checkout main'

accepts() {
  printf '%s\n' "$@" > "$work/doc.md"
  (require_only_recovery_git_commands "$work/doc.md") 2> "$work/error" || { echo "refused, expected accepted: $*" >&2; exit 1; }
}
refuses() {
  local expected="$1"
  shift
  printf '%s\n' "$@" > "$work/doc.md"
  if (require_only_recovery_git_commands "$work/doc.md") 2> "$work/error"; then
    echo "accepted, expected refused: $*" >&2
    exit 1
  fi
  grep -qxF "$expected" "$work/error" || { echo "expected '$expected', got:" >&2; cat "$work/error" >&2; exit 1; }
}

accepts 'no command at all'
accepts "$compiler" "$cli"
accepts "$cli"
accepts 'Minecart writes Git tree checksums; see https://github.com/amberframework/amber.git and .git/config'

tap='git -C "$(brew --repo amberframework/amber_cli)"'
full=3514efee814ac622976c8e722f364cc6566f9760
for command in "checkout --detach $full" "checkout --detach 3514efee" "checkout v2.0.25" "switch --detach $full" "reset --hard 3514efee" "checkout main~1" "fetch origin"; do
  refuses "2:$tap $command" "$compiler" "$tap $command" "$cli"
done
refuses "1:$tap checkout \\" "$tap checkout \\" "  --detach $full"
refuses '1:git \' 'git \' "  -C tap checkout $full"
refuses '1:git' 'git'
refuses "1:  $cli && echo" "  $cli && echo"
refuses "1:cd tap && git checkout $full" "cd tap && git checkout $full"
for program in /usr/bin/git ./git '"git"' '"/usr/bin/git"' 'command git'; do
  refuses "2:${tap/#git/$program} checkout --detach 3514efee" "$cli" "${tap/#git/$program} checkout --detach 3514efee"
done
echo "tap git command checks passed"
