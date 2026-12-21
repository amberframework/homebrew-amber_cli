# Homebrew Tap for Amber CLI

This is the Homebrew distribution layer for the standalone
[Amber CLI](https://github.com/amberframework/amber_cli), `amber-lsp`, and
[Minecart](https://github.com/crimson-knight/shards). The formulas target Amber
V2. They conflict with the old `amber` formula.

## Install

New to Amber V2? Start with the [onboarding guide](https://github.com/amberframework/amber_cli/blob/main/docs/ONBOARDING.md), which holds the pinned commands and what to check after each step.

Tap the compiler tap and this tap, trust the three formulae the install loads,
pin both taps to their audited commits, then install:

```bash
brew tap crimson-knight/agent-crystal
brew tap amberframework/amber_cli
brew trust --formula crimson-knight/agent-crystal/agent-crystal amberframework/amber_cli/minecart amberframework/amber_cli/amber_cli
git -C "$(brew --repo crimson-knight/agent-crystal)" fetch origin &&
  git -C "$(brew --repo crimson-knight/agent-crystal)" checkout --detach 0f9253ae5b38c046ae06eebb09461812cb59d69a &&
  git -C "$(brew --repo amberframework/amber_cli)" fetch origin &&
  git -C "$(brew --repo amberframework/amber_cli)" checkout --detach 3514efee814ac622976c8e722f364cc6566f9760 &&
  HOMEBREW_NO_AUTO_UPDATE=1 brew install amberframework/amber_cli/amber_cli
```

The trust line lets Homebrew load the compiler and Minecart formulae that
`amber_cli` depends on. The two checkouts pin each tap to the audited commit
that the onboarding guide also uses, and the `&&` chain stops before the
install if a fetch or checkout fails; installing from the moving tip of a tap
leaves the formula revision unpinned.

The formula installs Amber CLI 2.0.27, `amber-lsp`, Minecart 2025.11.25.11, the
AgentC Crystal compiler (`crimson-knight/agent-crystal`, which provides
`crystal-alpha`), and the PostgreSQL client library.
On Apple silicon with macOS 26 or later and on Linux (arm64 and x86_64),
Homebrew pours prebuilt bottles of Amber CLI and Minecart, each pinned by
SHA-256 in its formula; other systems build them from source.
Its two release source archives have exact versions and SHA-256 checksums.
Minecart verifies every CLI Crystal dependency against `shard.lock` before
compilation. The CLI formula installs
`share/amber_cli/checksums.txt` with the installed `amber-lsp` digest so agent
hooks can verify the binary. Homebrew core dependencies are resolved by the
installed core catalog. `brew trust` authorizes loading the formulae; it does
not freeze the tap. The commit checkout and `HOMEBREW_NO_AUTO_UPDATE=1` guard the formula
used for the install.

Both source archives are published release assets: Amber CLI
[v2.0.27](https://github.com/amberframework/amber_cli/releases/tag/v2.0.27) and
Minecart [v2025.11.25.11](https://github.com/crimson-knight/shards/releases/tag/v2025.11.25.11).
Each formula pins its archive's SHA-256, and a mismatch stops the install.

`amber-lsp` and `amber setup:agent` also work in plain Crystal apps and shards;
see the [agent tooling guide](https://github.com/amberframework/amber_cli/blob/main/docs/guides/ai-assistants.md).

## Verify with a web app

```bash
amber --version
test -x "$(command -v amber-lsp)"
minecart --version
amber new amber_beta_smoke --type web -y
cd amber_beta_smoke
minecart install --frozen --skip-ai-docs
crystal-alpha spec
crystal-alpha build src/amber_beta_smoke.cr -o bin/amber_beta_smoke
amber watch
```

`amber new` writes exact root dependency versions, `.minecart-policy.yml`, a
`shard.lock` with Git tree checksums, and `.claude/` assistant setup. Commit the
lockfile with the app. `--no-deps` intentionally skips Minecart installation
and assistant setup; run those commands before using the app.

## Updates and troubleshooting

Review a new tap commit and both formula checksums before moving the checkout.
Then run `HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade amberframework/amber_cli/amber_cli`.
Minecart replaces the `shards-alpha` formula and installs a `shards-alpha`
command of its own, so run `brew uninstall shards-alpha` first if it is
installed.
To inspect a conflicting executable, run `type -a amber` and
`brew list --versions amber_cli`. Report formula problems at
<https://github.com/amberframework/homebrew-amber_cli/issues> with the OS,
architecture, `brew config`, `amber --version`, and complete error output.
