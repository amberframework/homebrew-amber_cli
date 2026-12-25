class Minecart < Formula
  desc "Crystal dependency manager with checksum locks and assistant setup"
  homepage "https://github.com/crimson-knight/shards"
  url "https://github.com/crimson-knight/shards/releases/download/v2025.11.25.14/minecart-source-2025.11.25.14.tar.gz"
  # Published asset of tag v2025.11.25.14 (commit 74a421d7e115ec63a926d23cb344987232514f9e,
  # tree 00df75469b1436582b8e221e2dfca4c416117dea): git archive of that commit.
  sha256 "03ae3004bc3ee23c11b72b748b1d26c1762c7e6547fb85c30fbdc8bc0d53506d"
  license "Apache-2.0"
  revision 1

  bottle do
    root_url "https://github.com/amberframework/homebrew-amber_cli/releases/download/minecart-2025.11.25.14_1"
    rebuild 1
    sha256 cellar: :any_skip_relocation, arm64_tahoe:  "39ccb5afc5be0e5ad0d3a20c615d302158718cb9a2cc5d4ed76af4c5d9645f63"
    sha256 cellar: :any,                 arm64_linux:  "50e1bf7f2f26e6f9f33bb5b86992b8a3e35449dd11613859bdd01f2dfbc1c22c"
    sha256 cellar: :any,                 x86_64_linux: "2588655f13b381f669f4e4a7588cf40bc1e131d5f932d55e021297571cef00b5"
  end

  # Minecart builds with the AgentC compiler and runs it to read the Crystal
  # version and to build shard executables. Its Mica and Beryl stand in for
  # PCRE2, libyaml, zlib, libiconv and OpenSSL, so Minecart links only the
  # operating system.
  # Built with agent-crystal 1.22.3-incremental-12 (tap commit 0ee95ef41587).
  # scripts/sync_downstreams.rb (crimson-knight/homebrew-agent-crystal) raises the revision when agent-crystal moves.
  depends_on "crimson-knight/agent-crystal/agent-crystal"

  conflicts_with "crimson-knight/tap/shards-alpha", because: "both install shards-alpha"

  def install
    # Crystal programs trust $PWD for Dir.current; Homebrew can keep a caller's $PWD it may not read.
    ENV["PWD"] = buildpath.to_s
    ENV["CRYSTAL_CACHE_DIR"] = (buildpath/".crystal-cache").to_s
    # A bottle runs on every machine of its architecture, so a bottle build targets the
    # baseline CPU: crystal-alpha otherwise tunes code for the build machine
    # (crimson-knight/crystal#125), and an x86_64 bottle built on a runner with AVX-512
    # stopped with SIGILL elsewhere. Beryl still picks faster paths at run time.
    # A Linux source build gets the same baseline (amberframework/homebrew-amber_cli#35):
    # host tuning on some hosted ubuntu-latest machines produced an instruction the CPU refused.
    if build.bottle? || OS.linux?
      cpu = if OS.mac?
        "apple-m1"
      elsif Hardware::CPU.arm?
        "generic"
      else
        "x86-64"
      end
      # Mica's inlined CRC32 path in Minecart falls outside the Linux Armv8.0
      # dispatch proof on incremental-11. Use its portable kernels on that target.
      options = "--mcpu #{cpu}"
      options += " -Dmica_generic_kernels" if OS.linux? && Hardware::CPU.arm?
      ENV["CRYSTAL_OPTS"] = options
    end
    system "make", "bin/minecart", "bin/shards-alpha", "release=1", "CRYSTAL=#{crystal_alpha}"
    libexec.install "bin/minecart", "bin/shards-alpha"
    # Minecart runs $CRYSTAL, so each command defaults it to the AgentC compiler.
    %w[minecart shards-alpha].each do |command_name|
      (bin/command_name).write_env_script libexec/command_name, CRYSTAL: "${CRYSTAL:-#{crystal_alpha}}"
    end
  end

  def crystal_alpha
    formula_opt_bin("crimson-knight/agent-crystal/agent-crystal")/"crystal-alpha"
  end

  test do
    # Homebrew can hand the test a $PWD it may not read, and Crystal's Dir.current stops on it.
    ENV["PWD"] = testpath.to_s
    ENV["SHARDS_CACHE_PATH"] = (testpath/"cache").to_s
    assert_match "Minecart 2025.11.25.14", shell_output("#{bin}/minecart --version")
    assert_match "Minecart 2025.11.25.14", shell_output("#{bin}/shards-alpha --version 2>&1")

    # Minecart links the operating system's own libraries and nothing else.
    if OS.mac?
      list_of_lines = shell_output("otool -L #{libexec}/minecart").lines.drop(1)
      list_of_libraries = list_of_lines.map { |line| line.strip.split.first }
      assert_equal ["/usr/lib/libSystem.B.dylib"], list_of_libraries
    else
      list_of_lines = shell_output("ldd #{libexec}/minecart").lines
      list_of_libraries = list_of_lines.map { |line| File.basename(line.strip.split.first) }
      system_library = /\A(linux-vdso\.so|libc\.so|libm\.so|libgcc_s\.so|libpthread\.so|libdl\.so|ld-linux|ld\.so)/
      assert_empty list_of_libraries.grep_v(system_library)
    end

    # A shard that requires a Crystal version makes Minecart ask the compiler for its own.
    (testpath/"shard.yml").write <<~YAML
      name: compiler_probe
      version: 0.1.0
      crystal: ">= 1.0.0"
    YAML
    system bin/"minecart", "install", "--skip-ai-docs"
    assert_path_exists testpath/"shard.lock"
  end
end
