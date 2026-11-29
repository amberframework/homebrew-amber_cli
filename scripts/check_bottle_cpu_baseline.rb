# Proves an x86_64 Linux bottle runs on the baseline CPU, not only on the CPU that
# built it. crystal-alpha tunes a build to the build machine's CPU unless --mcpu is
# given (crimson-knight/crystal#125), so a bottle built on a runner with AVX-512
# stopped with SIGILL on a runner without it. Two checks, both must pass:
#
#   1. Static: every x86-64 ELF file in the keg is disassembled, and no instruction
#      outside Beryl's dispatched cryptography may use an AVX or AVX-512 register
#      (ymm, zmm) or an AVX-512 mask register (k1-k7). Beryl's dispatched code is
#      (a) any function under Beryl::Crypto, which checks the processor before it
#      runs, and (b) Beryl's constant-time AVX2 table select
#      (FieldsInAssembly.select_entry_avx2_statement), inline assembly behind
#      ProcessorFeatures::HAS_AVX2 that LLVM inlines into callers such as
#      TLS::ClientHandshake#complete. (b) is recognized by its exact shape: it
#      opens with `vpbroadcastq %xmm13,%ymm13`, closes with `vzeroupper`, and in
#      between uses only the macro's own AVX2 instructions, never a zmm or mask
#      register.
#   2. Run: the formula's commands (its --version and the commands its test runs)
#      run under qemu-x86_64 user mode with a baseline CPU model (qemu64: SSE2 and
#      SSE3, no SSE4, AVX or AVX-512) and must exit 0.
#
# usage: ruby scripts/check_bottle_cpu_baseline.rb --qemu QEMU_X86_64 --cpu MODEL FORMULA KEG_DIR
require "fileutils"
require "open3"
require "tmpdir"

DISPATCHED_FUNCTION = /Beryl::Crypto::/
WIDE_REGISTER = /%(?:ymm|zmm)\d+|%k[1-7]\b/
AVX512_REGISTER = /%zmm\d+|%k[1-7]\b/
TABLE_SELECT_OPENING = /\svpbroadcastq\s+%xmm13,\s*%ymm13\s*\z/
TABLE_SELECT_CLOSING = /\svzeroupper\s*\z/
TABLE_SELECT_INSTRUCTION = /\s(?:vmovq|vpbroadcastq|vpcmpeqq|vpxor|vpand|vpor|vpsubq|vmovdqu)\s/
FUNCTION_HEADER = /\A[0-9a-f]+ <(.*)>:\z/

qemu = nil
cpu_model = nil
list_of_arguments = ARGV.dup
until list_of_arguments.empty?
  argument = list_of_arguments.shift
  case argument
  when "--qemu" then qemu = list_of_arguments.shift
  when "--cpu" then cpu_model = list_of_arguments.shift
  else break list_of_arguments.unshift(argument)
  end
end
formula_name, keg_directory = list_of_arguments
abort "usage: check_bottle_cpu_baseline.rb --qemu QEMU --cpu MODEL FORMULA KEG_DIR" unless qemu && cpu_model && formula_name && keg_directory
abort "no keg at #{keg_directory}" unless File.directory?(keg_directory)

def x86_64_elf?(path)
  header = File.binread(path, 20)
  header && header.bytesize == 20 && header.start_with?("\x7FELF".b) && header.byteslice(18, 2).unpack1("v") == 62
rescue SystemCallError
  false
end

list_of_problems = []
list_of_elf_files = Dir.glob(File.join(keg_directory, "**", "*")).select { |path| File.file?(path) && !File.symlink?(path) && x86_64_elf?(path) }
list_of_problems << "no x86-64 ELF file in #{keg_directory}" if list_of_elf_files.empty?
list_of_elf_files.each do |path|
  disassembly, status = Open3.capture2("objdump", "-d", "--no-show-raw-insn", path)
  next list_of_problems << "objdump failed on #{path}" unless status.success?

  count_by_function = Hash.new(0)
  function_name = "(none)"
  is_inside_table_select = false
  disassembly.each_line do |line|
    line = line.chomp
    if (match = line.match(FUNCTION_HEADER))
      function_name = match[1]
      is_inside_table_select = false
    elsif line.match?(TABLE_SELECT_OPENING)
      is_inside_table_select = true
    elsif is_inside_table_select && line.match?(TABLE_SELECT_CLOSING)
      is_inside_table_select = false
    elsif line.match?(WIDE_REGISTER) && !function_name.match?(DISPATCHED_FUNCTION)
      is_table_select_instruction = is_inside_table_select &&
                                    line.match?(TABLE_SELECT_INSTRUCTION) && !line.match?(AVX512_REGISTER)
      count_by_function[function_name] += 1 unless is_table_select_instruction
    end
  end
  relative_path = path.delete_prefix(keg_directory + "/")
  if count_by_function.empty?
    puts "static  #{relative_path}: no ymm/zmm/k-mask instruction outside Beryl::Crypto"
  else
    total = count_by_function.values.sum
    puts "static  #{relative_path}: #{total} ymm/zmm/k-mask instructions in #{count_by_function.size} functions outside Beryl::Crypto, for example:"
    count_by_function.sort_by { |_, count| -count }.first(8).each { |name, count| puts "          #{count} #{name[0, 140]}" }
    list_of_problems << "#{relative_path} is built for a CPU above the x86-64 baseline"
  end
end

def run_under_qemu(qemu, cpu_model, list_of_command_words, directory, environment = {})
  output, status = Open3.capture2e(environment, qemu, "-cpu", cpu_model, *list_of_command_words, chdir: directory)
  [output, status]
end

keg = keg_directory
work_directory = Dir.mktmpdir("cpu-baseline")
crystal_alpha = `brew --prefix crimson-knight/agent-crystal/agent-crystal`.strip + "/bin/crystal-alpha"
path_with_compiler = "#{File.dirname(crystal_alpha)}:#{ENV.fetch("PATH")}"
list_of_runs =
  case formula_name
  when "minecart"
    File.write(File.join(work_directory, "shard.yml"), "name: compiler_probe\nversion: 0.1.0\ncrystal: \">= 1.0.0\"\n")
    environment = { "CRYSTAL" => crystal_alpha, "PWD" => work_directory, "SHARDS_CACHE_PATH" => File.join(work_directory, "cache") }
    [[["#{keg}/libexec/minecart", "--version"], environment, /Minecart \d/],
     [["#{keg}/libexec/minecart", "install", "--skip-ai-docs"], environment, nil]]
  when "amber_cli"
    File.write(File.join(work_directory, "formula_check.cr"), "puts \"amber-lsp formula check\"\n")
    environment = { "PATH" => path_with_compiler, "PWD" => work_directory }
    app_environment = environment.merge("PWD" => File.join(work_directory, "brew_test_app"))
    [[["#{keg}/bin/amber", "--version"], environment, /Amber CLI v\d/],
     [["#{keg}/bin/amber-lsp", "--version"], environment, /amber-lsp \d/],
     [["#{keg}/bin/amber", "new", "brew_test_app", "--type", "web", "-y", "--no-deps"], environment, nil],
     [["#{keg}/bin/amber-lsp", "--check", File.join(work_directory, "formula_check.cr")], environment, /amber-lsp: (?:covered|declined)/, nil, [0, 2]],
     [["#{keg}/bin/amber-lsp", "lookup", "Dir.mkdir_p"], app_environment, /amber-lsp lookup: found/, "brew_test_app"]]
  else
    abort "no qemu commands are listed for #{formula_name}"
  end

# A run passes when it exits with one of its listed statuses (0 unless listed; amber-lsp
# --check exits 2 when it declines a file, which the formula test accepts) and prints what
# it should. A signal, SIGILL included, always fails.
list_of_runs.each do |list_of_command_words, environment, expected_output, subdirectory, list_of_exit_statuses|
  list_of_exit_statuses ||= [0]
  directory = subdirectory ? File.join(work_directory, subdirectory) : work_directory
  output, status = run_under_qemu(qemu, cpu_model, list_of_command_words, directory, environment)
  shown = "#{File.basename(list_of_command_words.first)} #{list_of_command_words.drop(1).join(" ")}".strip
  if list_of_exit_statuses.include?(status.exitstatus) && (expected_output.nil? || output.match?(expected_output))
    puts "qemu    #{cpu_model}: #{shown}: exit #{status.exitstatus}"
  else
    signal = status.signaled? ? " (signal #{status.termsig})" : ""
    puts "qemu    #{cpu_model}: #{shown}: exit #{status.exitstatus.inspect}#{signal}\n#{output.lines.last(10).join}"
    list_of_problems << "#{shown} did not run on #{cpu_model}"
  end
end
FileUtils.rm_rf(work_directory)

if list_of_problems.empty?
  puts "PASS #{formula_name}: runs on the x86-64 baseline (#{cpu_model})"
else
  puts "FAIL #{formula_name}:"
  list_of_problems.each { |problem| puts "  - #{problem}" }
  exit 1
end
