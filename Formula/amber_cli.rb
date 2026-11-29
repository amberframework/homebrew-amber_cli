class AmberCli < Formula
  desc "Command-line tool and LSP for the Amber web framework (Crystal)"
  homepage "https://amberframework.org"
  url "https://github.com/amberframework/amber_cli/releases/download/v2.0.19/amber_cli-source-2.0.19.tar.gz"
  # Published asset of CLI tag v2.0.19 (commit 4da80e0beb5fad6c7e9cafcc02807f996bd59855);
  # its contents equal that tree.
  sha256 "15b543320d3a7993bc7d3d05a224b097525f0fd86a0eabbe16cb655d43c38710"
  license "MIT"

  bottle do
    root_url "https://github.com/amberframework/homebrew-amber_cli/releases/download/amber_cli-2.0.19"
    rebuild 1
    sha256               arm64_tahoe:  "03f4e1d08bea20151cf2f96941618f01a9c9e4d07ce94e113fcdd38d565f726e"
    sha256 cellar: :any, arm64_linux:  "d14bea2fa1076ff2664f478a6e95de8cd9969148656c117c6f85ab1902adb49f"
    sha256 cellar: :any, x86_64_linux: "3b982f5cc4b4cc390130beb10842939088c5023dd1d6d8ebbf97c7f3248380ac"
  end

  # amber and amber-lsp build with the AgentC compiler, and amber-lsp runs it to index projects.
  # Built with agent-crystal 1.22.3-incremental-7 (tap commit a6188b33f6ac).
  # scripts/sync_downstreams.rb (crimson-knight/homebrew-agent-crystal) raises the revision when agent-crystal moves.
  depends_on "crimson-knight/agent-crystal/agent-crystal"
  # No binary links libpq. `amber database connect` runs `psql` for a PostgreSQL app
  # (src/amber_cli/commands/database.cr); libpq provides it. libpq is keg-only, so
  # the caveats say how to put its bin on PATH.
  depends_on "libpq"
  depends_on "minecart"

  conflicts_with "amber", because: "both install the amber binary"

  def install
    # Crystal programs trust $PWD for Dir.current and stop when they cannot stat it. Homebrew
    # keeps the caller's $PWD but denies reads under ~/Documents, ~/.claude and similar folders,
    # so a build started from one of them crashed minecart and crystal. Use the build directory.
    ENV["PWD"] = buildpath.to_s
    ENV["SHARDS_CACHE_PATH"] = (buildpath/".minecart-cache").to_s
    ENV["CRYSTAL_CACHE_DIR"] = (buildpath/".crystal-cache").to_s
    # The source archive has no git checkout, so the formula names the commit amber-lsp reports.
    ENV["AMBER_CLI_BUILD_COMMIT"] = "4da80e0beb5f"
    # --frozen installs exactly shard.lock and verifies each shard's SHA-256 checksum.
    system "minecart", "install", "--frozen", "--production", "--skip-ai-docs",
           "--skip-postinstall", "--skip-executables"
    # Neither binary calls OpenSSL: Beryl does amber's cryptography and its database
    # drivers speak TLS 1.3 on Beryl, and amber-lsp's Digest runs on Beryl in
    # agent-crystal 1.22.3-incremental-7. -Dwithout_openssl makes any OpenSSL use a
    # build error, so neither binary links libssl or libcrypto.
    system crystal_alpha, "build", "src/amber_cli.cr", "-Dwithout_openssl", "--release", "--mcpu", baseline_cpu,
           "-o", "amber"
    system crystal_alpha, "build", "src/amber_lsp.cr", "-Dwithout_openssl", "--release", "--mcpu", baseline_cpu,
           "-o", "amber-lsp"
    bin.install "amber", "amber-lsp"

    api_directory = pkgshare/"api"
    api_directory.mkpath
    api_directory.install buildpath/"src/amber_lsp/cards/crystal.yml"
  end

  # Agent hooks check amber-lsp against share/amber_cli/checksums.txt. Homebrew
  # rewrites and re-signs the binary when it bottles and pours it, so the digest is
  # taken here, of the bytes the keg finally holds.
  post_install_steps do
    run "/usr/bin/shasum", args:           ["-a", "256", "amber-lsp"],
                           chdir:          "{{bin}}",
                           stdout_path:    "{{pkgshare}}/checksums.txt",
                           writable_paths: ["{{pkgshare}}"]
  end

  def caveats
    <<~EOS
      `amber database connect` runs psql for a PostgreSQL app and sqlite3 for a
      SQLite app. macOS includes sqlite3. On Linux, install it with
      `brew install sqlite` or the system package.

      psql comes from libpq, which Homebrew keeps off PATH. To use it, add libpq
      to PATH:
        echo 'export PATH="#{formula_opt_bin("libpq")}:$PATH"' >> ~/.zshrc
    EOS
  end

  def crystal_alpha
    formula_opt_bin("crimson-knight/agent-crystal/agent-crystal")/"crystal-alpha"
  end

  # crystal-alpha tunes a build to the CPU it runs on unless --mcpu names one, so a
  # bottle built on one runner could stop with SIGILL on an older CPU. Bottles target
  # each platform's baseline: Apple M1 on macOS, x86-64 (v1) and ARMv8.0 on Linux.
  # A build from source uses the same baseline, so it behaves like the bottle.
  def baseline_cpu
    return "apple-m1" if OS.mac?

    Hardware::CPU.arm? ? "generic" : "x86-64"
  end

  test do
    # Same $PWD reset as install: the test sandbox denies the same folders.
    ENV["PWD"] = testpath.to_s
    assert_match "Amber CLI v2.0.19", shell_output("#{bin}/amber --version")
    assert_equal "amber-lsp 1.0.0 (amber_cli 2.0.19, commit 4da80e0beb5f)\n",
                 shell_output("#{bin}/amber-lsp --version")
    assert_match "Minecart 2025.11.25.10", shell_output("#{formula_opt_bin("minecart")}/minecart --version")
    checksum_path = pkgshare/"checksums.txt"
    amber_lsp_sha256 = (bin/"amber-lsp").sha256
    assert_equal "#{amber_lsp_sha256}  amber-lsp\n", checksum_path.read
    api_card_path = pkgshare/"api/crystal.yml"
    assert_path_exists api_card_path
    assert_equal "80bf5dff1c453a94d91da83c0f99a093a2997f8070b6a04af4b02b8c03cd454d", api_card_path.sha256

    system bin/"amber", "new", "brew_test_app", "--type", "web", "-y", "--no-deps"
    shard = (testpath/"brew_test_app"/"shard.yml").read
    policy = (testpath/"brew_test_app"/".minecart-policy.yml").read
    assert_match "commit: 500af63dc8b3b30d796b8564653b04b6181be813 # v2.0.0-beta.17", shard
    assert_match "commit: 90b542bc7e20828834ec945941b560a676e5d3ba # v0.30.0", shard
    assert_match "commit: 29afae38c14f82c61084dbf88cd0f2b8db169afd # v0.41.0", shard
    assert_match "require_exact: true", policy

    # amber links no OpenSSL, no C SQLite (migrations run on Grant's own engine) and no
    # libpq; amber-lsp links no OpenSSL and no libpq.
    library_listing = OS.mac? ? "otool -L" : "ldd"
    refute_match(/libssl|libcrypto|libsqlite3|libpq/, shell_output("#{library_listing} #{bin}/amber"))
    refute_match(/libssl|libcrypto|libpq/, shell_output("#{library_listing} #{bin}/amber-lsp"))

    ENV.prepend_path "PATH", crystal_alpha.dirname

    check_file = testpath/"formula_check.cr"
    check_file.write("puts \"amber-lsp formula check\"\n")
    check_output = IO.popen([bin/"amber-lsp", "--check", check_file.to_s], &:read)
    assert_match(/\Aamber-lsp: (?:covered|declined)\b/, check_output)

    # Lookup indexes a project, so run it inside the generated app.
    cd testpath/"brew_test_app" do
      lookup_output = shell_output("#{bin}/amber-lsp lookup 'Dir.mkdir_p'")
      assert_match(/amber-lsp lookup: found\b/, lookup_output)
      assert_match(/Dir\.mkdir_p/, lookup_output)
    end
  end
end
