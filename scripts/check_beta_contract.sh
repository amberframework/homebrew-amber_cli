#!/usr/bin/env bash
set -euo pipefail

grep -F 'brew trust --tap amberframework/amber_cli' .github/workflows/validate-install.yml
grep -F 'brew install amberframework/amber_cli/amber_cli' .github/workflows/validate-install.yml

# Homebrew 7 loads formulae from non-official taps only after they are trusted,
# so the README taps both taps, trusts the three formulae, and pins both taps
# to audited commits before installing, with the pin and install steps chained
# by && so a failed fetch or checkout stops the install. Each line must appear
# whole and in this order.
require_ordered_lines() {
  local doc="$1"
  shift
  local missing
  # The lines must form one unbroken run in the file. Leading indentation is
  # ignored, so a continued command inside a code block still counts.
  missing="$(printf '%s\n' "$@" | awk '
    NR == FNR { wanted[++count] = $0; next }
    found == count { next }
    {
      line = $0
      sub(/^[ \t]+/, "", line)
      if (line == wanted[found + 1]) found++
      else if (line == wanted[1]) found = 1
      else found = 0
    }
    END { if (found < count) print wanted[found + 1] }' - "$doc")"
  if [ -n "$missing" ]; then
    echo "$doc does not have the Homebrew install lines as one unbroken, ordered run; expected next: $missing" >&2
    exit 1
  fi
}
require_ordered_lines README.md \
  'brew tap crimson-knight/agent-crystal' \
  'brew tap amberframework/amber_cli' \
  'brew trust --formula crimson-knight/agent-crystal/agent-crystal amberframework/amber_cli/minecart amberframework/amber_cli/amber_cli' \
  'git -C "$(brew --repo crimson-knight/agent-crystal)" fetch origin &&' \
  'git -C "$(brew --repo crimson-knight/agent-crystal)" checkout --detach 0f9253ae5b38c046ae06eebb09461812cb59d69a &&' \
  'git -C "$(brew --repo amberframework/amber_cli)" fetch origin &&' \
  'git -C "$(brew --repo amberframework/amber_cli)" checkout --detach 3514efee814ac622976c8e722f364cc6566f9760 &&' \
  'HOMEBREW_NO_AUTO_UPDATE=1 brew install amberframework/amber_cli/amber_cli'
grep -F 'depends_on "minecart"' Formula/amber_cli.rb
grep -F 'depends_on "crimson-knight/agent-crystal/agent-crystal"' Formula/amber_cli.rb Formula/minecart.rb
if grep -F 'depends_on "crystal"' Formula/amber_cli.rb Formula/minecart.rb; then exit 1; fi
if grep -F 'mysql-client' Formula/amber_cli.rb; then exit 1; fi
grep -F 'conflicts_with "amber"' Formula/amber_cli.rb
grep -F 'minecart install --frozen' README.md .github/workflows/validate-install.yml
grep -F 'amber database migrate' .github/workflows/validate-install.yml
grep -F 'env AMBER_ENV=test amber database migrate' .github/workflows/validate-install.yml
grep -F 'ubuntu-24.04-arm' .github/workflows/validate-install.yml

test ! -e .github/workflows/update-formula.yml
test "$(grep -c 'sha256 "[0-9a-f]\{64\}"' Formula/amber_cli.rb)" -eq 1
test "$(grep -c 'sha256 "[0-9a-f]\{64\}"' Formula/minecart.rb)" -eq 1

# The README names the Amber CLI and Minecart versions the formulas install, and
# no other three-part version.
formula_versions="$(sed -nE 's|^  url ".*/releases/download/v([^/]+)/.*|\1|p' Formula/amber_cli.rb Formula/minecart.rb | sort)"
test "$(echo "$formula_versions" | wc -l)" -eq 2
readme_versions="$(grep -oE '[0-9]+(\.[0-9]+){2,}(-[a-z]+[.-]?[0-9]+)*' README.md | sort -u)"
if [ "$readme_versions" != "$formula_versions" ]; then
  echo "README.md names these versions:" $readme_versions >&2
  echo "The formulas install these:" $formula_versions >&2
  exit 1
fi

echo "Homebrew Amber CLI beta contract checks passed"
