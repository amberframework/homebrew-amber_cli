# Load each real recipe with a private Homebrew DSL. Capture its commands up
# to compilation. The hosted jobs check the actual bottles and CPU floor.
require "pathname"

class Formula
  %i[desc homepage url version sha256 license revision depends_on conflicts_with test bottle post_install_steps].each do |name|
    define_singleton_method(name) { |*| }
  end

  def build
    self
  end

  def bottle?
    ENV.fetch("TEST_BUILD") == "bottle"
  end

  def buildpath
    Pathname.pwd
  end

  def formula_opt_bin(_formula)
    Pathname.pwd
  end

  def system(command, *args)
    return if command == "minecart"

    if command == "make"
      abort "Expected both executables" unless args.take(2) == %w[bin/minecart bin/shards-alpha]
      throw :build, {"minecart" => ENV["CRYSTAL_OPTS"]}
    end
    abort "Unexpected build" unless command == crystal_alpha && args.first == "build"

    @options ||= {}
    @options[args.last] = [ENV["CRYSTAL_OPTS"], *args.grep(/^-D(mica|grant)_/)].compact.join(" ")
    throw :build, @options if args.last == "amber-lsp"
  end
end

module OS
  def self.mac?
    ENV.fetch("TEST_OS") == "macos"
  end

  def self.linux?
    ENV.fetch("TEST_OS") == "linux"
  end
end

module Hardware
  module CPU
    def self.arm?
      ENV.fetch("TEST_ARCH") == "arm64"
    end

    def self.intel?
      ENV.fetch("TEST_ARCH") == "x86_64"
    end
  end
end

require_relative "../Formula/minecart"
require_relative "../Formula/amber_cli"

targets = {
  %w[macos arm64] => "--mcpu apple-m1",
  %w[linux arm64] => "--mcpu generic",
  %w[linux x86_64] => "--mcpu x86-64",
}
targets.each do |(os, arch), cpu|
  %w[bottle source].each do |build|
    ENV.update("TEST_OS" => os, "TEST_ARCH" => arch, "TEST_BUILD" => build)
    ENV.delete("CRYSTAL_OPTS")
    minecart = catch(:build) { Minecart.new.install }
    ENV.delete("CRYSTAL_OPTS")
    cli = catch(:build) { AmberCli.new.install }
    # Bottles and every Linux build (#35) target the baseline CPU; only a macOS
    # source build is tuned for its host.
    baseline = build == "bottle" || os == "linux" ? cpu : ""
    portable = os == "linux" && arch == "arm64"
    flags = portable ? "#{cpu} -Dmica_generic_kernels" : baseline
    # Only amber carries Grant's SQLite engine; on x86_64 Linux it uses the portable reader.
    amber_flags = os == "linux" && arch == "x86_64" ? "#{cpu} -Dgrant_generic_kernels" : flags
    expected = {"minecart" => flags.empty? ? nil : flags, "amber" => amber_flags, "amber-lsp" => baseline}
    actual = minecart.merge(cli)
    abort "#{os} #{arch} #{build}: expected #{expected.inspect}, got #{actual.inspect}" unless expected == actual
    puts "PASS #{os} #{arch} #{build}"
  end
end
