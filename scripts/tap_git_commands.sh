# Sourced by the doc check. require_only_recovery_git_commands DOC passes when the
# only git commands in DOC are the two that return a tap to its released state.
# The formulae pin each release and checksum, so the docs name no tap revision that
# could grow old: a full or short commit, a tag, a branch, or a command continued on
# the next line. On failure it names each other line and exits 1.
# scripts/tap_git_commands_test.sh holds its boundary cases.
require_only_recovery_git_commands() {
  local doc="$1"
  local others
  others="$(grep -nE '(^|[^[:alnum:]_./-])git([[:space:]]|\\?$)' "$doc" | grep -vxF \
    -e "$(grep -nxF 'git -C "$(brew --repo crimson-knight/agent-crystal)" checkout main' "$doc")" \
    -e "$(grep -nxF 'git -C "$(brew --repo amberframework/amber_cli)" checkout main' "$doc")")" || true
  if [ -n "$others" ]; then
    echo "$doc has git commands other than the two that return a tap to main; the install steps use the released packages:" >&2
    echo "$others" >&2
    exit 1
  fi
}
