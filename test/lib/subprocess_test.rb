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
end
