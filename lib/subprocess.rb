require "open3"

# Runs a command with input on stdin and a time limit. Arguments are passed
# straight to the process, never through a shell.
module Subprocess
  class Timeout < StandardError; end

  Result = Struct.new(:stdout, :stderr, :status)

  module_function

  def run(args, input:, timeout:, chdir:)
    Open3.popen3(*args, chdir: chdir.to_s, pgroup: true) do |stdin, stdout, stderr, wait|
      # Writing in a thread keeps the timeout in force even if the process
      # stops reading; a process that exits early just leaves input unread.
      writer = Thread.new do
        stdin.write(input)
      rescue Errno::EPIPE
        nil
      ensure
        stdin.close
      end
      out = Thread.new { stdout.read }
      err = Thread.new { stderr.read }

      unless wait.join(timeout)
        kill(wait.pid)
        # Bounded: a grandchild that left the group could hold the pipes open.
        [ wait, writer, out, err ].each { |thread| thread.join(5) }
        raise Timeout, "no answer within #{timeout.inspect}"
      end
      writer.join
      Result.new(out.value, err.value, wait.value)
    end
  end

  def kill(pid)
    Process.kill("KILL", -pid)
  rescue Errno::ESRCH
    # Already exited.
  end
end
