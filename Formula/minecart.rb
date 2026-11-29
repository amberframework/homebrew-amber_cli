class Minecart < Formula
  desc "Crystal dependency manager with checksum locks and assistant setup"
  homepage "https://github.com/crimson-knight/shards"
  url "https://github.com/crimson-knight/shards/releases/download/v2025.11.25.10/minecart-source-2025.11.25.10.tar.gz"
  # Published asset of tag v2025.11.25.10 (commit 3f64555a923f8e9f6a61b99d99d81b607a2ff7c4,
  # tree 23113d32d216c679b4327c6c0b0cc5633ece3397): git archive of that commit.
  version "2025.11.25.10"
  sha256 "fc6727f031031eef05da54054a331c8dc004f8fef23878a30f6d43f77c53e671"
  license "Apache-2.0"
  revision 2

  bottle do
    root_url "https://github.com/amberframework/homebrew-amber_cli/releases/download/minecart-2025.11.25.10_2"
    rebuild 1
    sha256 cellar: :any_skip_relocation, arm64_tahoe:  "2a3427f6c9cf8376975ab3049a551d1c8208dbf5eda4ad1d3719d383ac75649b"
    sha256 cellar: :any,                 arm64_linux:  "df7c19ffe88a11f2d1a023322426942df3ddc9fbd3f8ca20e85058626c65e3ba"
    sha256 cellar: :any,                 x86_64_linux: "d603a467eb48e98820f46bb4c32d0463ccf144c1c41b68662a42aac31f67fadc"
  end

  # Minecart builds with the AgentC compiler and runs it to read the Crystal
  # version and to build shard executables. Its Mica and Beryl stand in for
  # PCRE2, libyaml, zlib, libiconv and OpenSSL, so Minecart links only the
  # operating system.
  # Built with agent-crystal 1.22.3-incremental-7 (tap commit a6188b33f6ac).
  # scripts/sync_downstreams.rb (crimson-knight/homebrew-agent-crystal) raises the revision when agent-crystal moves.
  depends_on "crimson-knight/agent-crystal/agent-crystal"

  conflicts_with "shards-alpha", because: "both install shards-alpha"

  def install
    # Crystal programs trust $PWD for Dir.current; Homebrew can keep a caller's $PWD it may not read.
    ENV["PWD"] = buildpath.to_s
    ENV["CRYSTAL_CACHE_DIR"] = (buildpath/".crystal-cache").to_s
    system "make", "bin/minecart", "bin/shards-alpha", "release=1", "CRYSTAL=#{crystal_alpha}",
           "FLAGS=--mcpu #{baseline_cpu}"
    libexec.install "bin/minecart", "bin/shards-alpha"
    # Minecart runs $CRYSTAL, so each command defaults it to the AgentC compiler.
    %w[minecart shards-alpha].each do |command_name|
      (bin/command_name).write_env_script libexec/command_name, CRYSTAL: "${CRYSTAL:-#{crystal_alpha}}"
    end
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
    # Homebrew can hand the test a $PWD it may not read, and Crystal's Dir.current stops on it.
    ENV["PWD"] = testpath.to_s
    ENV["SHARDS_CACHE_PATH"] = (testpath/"cache").to_s
    assert_match "Minecart 2025.11.25.10", shell_output("#{bin}/minecart --version")
    assert_match "Minecart 2025.11.25.10", shell_output("#{bin}/shards-alpha --version 2>&1")

    # Minecart links the operating system's own libraries and nothing else.
    if OS.mac?
      list_of_lines = shell_output("otool -L #{libexec}/minecart").lines.drop(1)
      list_of_libraries = list_of_lines.map { |line| line.strip.split.first }
      assert_equal ["/usr/lib/libSystem.B.dylib"], list_of_libraries
    else
      list_of_lines = shell_output("ldd #{libexec}/minecart").lines
      list_of_libraries = list_of_lines.map { |line| File.basename(line.strip.split.first) }
      operating_system_library = /\A(linux-vdso\.so|libc\.so|libm\.so|libgcc_s\.so|libpthread\.so|libdl\.so|ld-linux|ld\.so)/
      assert_empty list_of_libraries.grep_v(operating_system_library)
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
