class AmberCli < Formula
  desc "Command-line tool and LSP for the Amber web framework (Crystal)"
  homepage "https://amberframework.org"
  url "https://github.com/amberframework/amber_cli/releases/download/v2.0.27/amber_cli-source-2.0.27.tar.gz"
  # Published asset of CLI tag v2.0.27 (commit 673306f9c9bfffa89f19b8815500ec232b3f9522);
  # its contents equal that tree.
  sha256 "1ad39df8fda9f5ae7c54db9f0849f7851a3d63dae8b21d9daf723ff9c81847df"
  license "MIT"
  revision 1

  bottle do
    root_url "https://github.com/amberframework/homebrew-amber_cli/releases/download/amber_cli-2.0.27_1"
    rebuild 1
    sha256               arm64_tahoe:  "946b501724a372945c5140f4141461931ee5f1bcdd012529d9bd30a9429be21f"
    sha256 cellar: :any, arm64_linux:  "be5863d22a34d5e471c1b22e5291275121057ca30c5cdce6c37478d16616857a"
    sha256 cellar: :any, x86_64_linux: "950b96d1551081ecc420455b94fbf2049f3ecd08c8dbd721515fe8eef162abe1"
  end

  # amber and amber-lsp build with the AgentC compiler, and amber-lsp runs it to index projects.
  # Built with agent-crystal 1.22.3-incremental-11 (tap commit bdd8c299845d).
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
    # A bottle runs on every machine of its architecture, so a bottle build targets the
    # baseline CPU: crystal-alpha otherwise tunes code for the build machine
    # (crimson-knight/crystal#125), and an x86_64 bottle built on a runner with AVX-512
    # stopped with SIGILL elsewhere. Beryl still picks faster paths at run time.
    # A Linux source build gets the same baseline (#35): crystal-alpha's host detection
    # on some hosted ubuntu-latest machines enabled an instruction the CPU then refused,
    # and amber exited with Illegal instruction (132). A macOS source build keeps host tuning.
    ENV["CRYSTAL_OPTS"] = "--mcpu #{bottle_baseline_cpu}" if baseline_cpu_build?
    # The source archive has no git checkout, so the formula names the commit amber-lsp reports.
    ENV["AMBER_CLI_BUILD_COMMIT"] = "673306f9c9bf"
    # --frozen installs exactly shard.lock and verifies each shard's SHA-256 checksum.
    system "minecart", "install", "--frozen", "--production", "--skip-ai-docs",
           "--skip-postinstall", "--skip-executables"
    # Neither binary calls OpenSSL: Beryl does amber's cryptography and its database
    # drivers speak TLS 1.3 on Beryl, and amber-lsp's Digest runs on Beryl in
    # agent-crystal 1.22.3-incremental-7. -Dwithout_openssl makes any OpenSSL use a
    # build error, so neither binary links libssl or libcrypto.
    # The Linux Armv8.0 scan finds an inlined CRC32 path in amber. Keep
    # amber-lsp's existing kernels and use portable Mica kernels for amber.
    cli_flags = ["-Dwithout_openssl", "--release"]
    cli_flags << "-Dmica_generic_kernels" if baseline_cpu_build? && OS.linux? && Hardware::CPU.arm?
    system crystal_alpha, "build", "src/amber_cli.cr", *cli_flags, "-o", "amber"
    system crystal_alpha, "build", "src/amber_lsp.cr", "-Dwithout_openssl", "--release", "-o", "amber-lsp"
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

  # Bottles and every Linux build target the baseline CPU, so a Linux source build
  # carries exactly the instructions the matching bottle does.
  def baseline_cpu_build?
    build.bottle? || OS.linux?
  end

  def bottle_baseline_cpu
    if OS.mac?
      "apple-m1"
    elsif Hardware::CPU.arm?
      "generic"
    else
      "x86-64"
    end
  end

  def crystal_alpha
    formula_opt_bin("crimson-knight/agent-crystal/agent-crystal")/"crystal-alpha"
  end

  test do
    # Same $PWD reset as install: the test sandbox denies the same folders.
    ENV["PWD"] = testpath.to_s
    assert_match "Amber CLI v2.0.27", shell_output("#{bin}/amber --version")
    assert_equal "amber-lsp 1.0.0 (amber_cli 2.0.27, commit 673306f9c9bf)\n",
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
    assert_match "commit: 2947357b8482715459e4fa9b2889c2cd3bc5171a # v2.0.0-beta.22", shard
    assert_match "commit: 10e5c8157d77790ec0f3c87bbfb1fc305b233878 # v0.31.3", shard
    assert_match "commit: 7f4e2659ed8a1a75aed34e56b2f7b2c7b18f220b # v0.44.1", shard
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
