#!/usr/bin/env bash
set -euo pipefail

grep -F 'brew trust --tap amberframework/amber_cli' .github/workflows/validate-install.yml
grep -F 'brew install amberframework/amber_cli/amber_cli' .github/workflows/validate-install.yml

# Homebrew 7 loads formulae from non-official taps only after they are trusted,
# so the README taps both taps, trusts the three formulae, then installs. The
# formulae pin each release and checksum, so the README names no tap commit that
# could grow old. Each line must appear whole and in this order.
# require_ordered_lines comes from scripts/ordered_lines.sh; run its boundary
# cases first so a broken matcher cannot pass the docs.
"$(dirname "$0")/ordered_lines_test.sh"
. "$(dirname "$0")/ordered_lines.sh"
require_ordered_lines README.md \
  'brew tap crimson-knight/agent-crystal' \
  'brew tap amberframework/amber_cli' \
  'brew trust --formula crimson-knight/agent-crystal/agent-crystal amberframework/amber_cli/minecart amberframework/amber_cli/amber_cli' \
  'brew install amberframework/amber_cli/amber_cli'
if grep -nE '(checkout|reset|switch).*[0-9a-f]{40}' README.md; then
  echo "README.md pins a tap commit; the install steps use the released packages" >&2
  exit 1
fi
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
