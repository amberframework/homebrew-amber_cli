class AmberCli < Formula
  desc "Command-line tool and LSP for the Amber web framework (Crystal)"
  homepage "https://amberframework.org"
  url "https://github.com/amberframework/amber_cli/releases/download/v2.0.33/amber_cli-source-2.0.33.tar.gz"
  # Published asset of CLI tag v2.0.33 (commit 647488da7b63a9652dda8f595f49f3ab6a6bd127);
  # its contents equal that tree.
  sha256 "7f555ae6cfea160c881ee85802e3549805091a243c2b1ef7bbe0d9577cbdebb8"
  license "MIT"

  bottle do
    root_url "https://github.com/amberframework/homebrew-amber_cli/releases/download/amber_cli-2.0.33"
    rebuild 2
    sha256 arm64_tahoe:  "5d4160d06fdaab2572fcf4f018f27940c12537c44a4b83b5b9e7eef8e6610003"
    sha256 arm64_linux:  "c5b801958386e275c0c1809f6f5826c5fbec51d726ba6887fcb500b705da1ccb"
    sha256 x86_64_linux: "c42ce6d1f0f7d34b0288d0d1bdab61d6a10b4cc71facd27429db3e200c442862"
  end

  # amber and amber-lsp build with the AgentC compiler, and amber-lsp runs it to index projects.
  # Built with agent-crystal 1.22.3-incremental-12 (tap commit 0ee95ef41587).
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
    if baseline_cpu_build?
      cpu = if OS.mac?
        "apple-m1"
      elsif Hardware::CPU.arm?
        "generic"
      else
        "x86-64"
      end
      ENV["CRYSTAL_OPTS"] = "--mcpu #{cpu}"
    end
    # The source archive has no git checkout, so the formula names the commit amber-lsp reports.
    ENV["AMBER_CLI_BUILD_COMMIT"] = "647488da7b63"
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
    # On x86_64 Linux, Grant's BMI2 varint reader runs behind a processor flag that the
    # compiler writes at three places since 2.0.30; the CPU floor scan accepts one. Use
    # Grant's portable kernels for amber there, which give the same results.
    cli_flags << "-Dgrant_generic_kernels" if baseline_cpu_build? && OS.linux? && Hardware::CPU.intel?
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

  def crystal_alpha
    formula_opt_bin("crimson-knight/agent-crystal/agent-crystal")/"crystal-alpha"
  end

  test do
    # Same $PWD reset as install: the test sandbox denies the same folders.
    ENV["PWD"] = testpath.to_s
    assert_match "Amber CLI v2.0.33", shell_output("#{bin}/amber --version")
    assert_equal "amber-lsp 1.0.0 (amber_cli 2.0.33, commit 647488da7b63)\n",
                 shell_output("#{bin}/amber-lsp --version")
    assert_match "Minecart 2025.11.25.15 ", shell_output("#{formula_opt_bin("minecart")}/minecart --version")
    checksum_path = pkgshare/"checksums.txt"
    amber_lsp_sha256 = (bin/"amber-lsp").sha256
    assert_equal "#{amber_lsp_sha256}  amber-lsp\n", checksum_path.read
    api_card_path = pkgshare/"api/crystal.yml"
    assert_path_exists api_card_path
    assert_equal "80bf5dff1c453a94d91da83c0f99a093a2997f8070b6a04af4b02b8c03cd454d", api_card_path.sha256

    system bin/"amber", "new", "brew_test_app", "--type", "web", "-y", "--no-deps"
    shard = (testpath/"brew_test_app"/"shard.yml").read
    policy = (testpath/"brew_test_app"/".minecart-policy.yml").read
    assert_match "commit: 0ebea9c8314bcfc6a166840e43715888d6c68099 # v2.0.0-beta.26", shard
    assert_match "commit: 5e6e3dbd77194c699ac4da30b0fc57a4cb7dba4b # v0.32.5", shard
    assert_match "commit: 8cf6749bfc6df133d0fcc646a37216141e97906d # v0.44.3", shard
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
