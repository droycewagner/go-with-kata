require "test_helper"

class SubprocessTest < ActiveSupport::TestCase
  def ruby(code) = [ RbConfig.ruby, "-e", code ]

  test "passes input on stdin and returns output and status" do
    result = Subprocess.run(ruby("print $stdin.read.upcase; warn 'note'"), input: "hi", timeout: 5, chdir: Dir.tmpdir)

    assert_equal [ "HI", "note\n", true ], [ result.stdout, result.stderr, result.status.success? ]
  end

  test "a process that exits without reading a large input still reports its output" do
    result = Subprocess.run(ruby("warn 'bad model'; exit 1"), input: "x" * 1_000_000, timeout: 5, chdir: Dir.tmpdir)

    assert_equal "bad model\n", result.stderr
    assert_not result.status.success?
  end

  test "times out even if the process never reads its input" do
    assert_raises(Subprocess::Timeout) do
      Subprocess.run(ruby("sleep 10"), input: "x" * 1_000_000, timeout: 0.5, chdir: Dir.tmpdir)
    end
  end

  test "yields each line of output as it arrives" do
    seen = []
    code = "$stdout.sync = true; puts 'one'; sleep 0.5; puts 'two'"
    result = Subprocess.run(ruby(code), input: "", timeout: 5, chdir: Dir.tmpdir) do |line|
      seen << [ line, Process.clock_gettime(Process::CLOCK_MONOTONIC) ]
    end

    assert_equal [ "one\n", "two\n" ], seen.map(&:first)
    # The first line came while the process was still running: lines held
    # until it exited would arrive together. (Not timed from the start, which
    # includes Ruby's startup: slower on CI.)
    assert_operator seen.last.last - seen.first.last, :>, 0.3
    assert_equal "one\ntwo\n", result.stdout
  end

  test "times out while yielding lines" do
    lines = []
    assert_raises(Subprocess::Timeout) do
      Subprocess.run(ruby("$stdout.sync = true; puts 'one'; sleep 10"), input: "", timeout: 0.5, chdir: Dir.tmpdir) { lines << it }
    end
    assert_equal [ "one\n" ], lines
  end

  test "a block that raises stops the process instead of waiting for it" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_raises(RuntimeError, match: /boom/) do
      Subprocess.run(ruby("$stdout.sync = true; puts 'one'; sleep 10"), input: "", timeout: 20, chdir: Dir.tmpdir) { raise "boom" }
    end

    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 3
  end
end
