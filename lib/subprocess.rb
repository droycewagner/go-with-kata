require "open3"

# Runs a command with input on stdin and a time limit. Arguments are passed
# straight to the process, never through a shell. Given a block, it also
# yields each line of output as it arrives, on the calling thread; if the
# block raises, the process is killed.
module Subprocess
  class Timeout < StandardError; end

  Result = Struct.new(:stdout, :stderr, :status)

  module_function

  def run(args, input:, timeout:, chdir:, &on_line)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout.to_f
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
      lines = Queue.new
      out = Thread.new do
        stdout.each_line.with_object(+"") { |line, all| all << line; lines << line if on_line }
      ensure
        lines.close
      end
      err = Thread.new { stderr.read }

      give_up = -> { raise Timeout, "no answer within #{timeout.inspect}" }

      if on_line
        while (line = lines.pop(timeout: [ deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC), 0 ].max))
          on_line.call(line)
        end
        give_up.call unless lines.closed? && lines.empty?
      end
      give_up.call unless wait.join([ deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC), 0 ].max)
      writer.join
      Result.new(out.value, err.value, wait.value)
    ensure
      # Ending early (a timeout, or the caller's block raising) must not
      # leave the process running: popen3 would wait for it to finish.
      if wait.alive?
        kill(wait.pid)
        # Bounded: a grandchild that left the group could hold the pipes open.
        [ wait, writer, out, err ].each { |thread| thread&.join(5) }
      end
    end
  end

  def kill(pid)
    Process.kill("KILL", -pid)
  rescue Errno::ESRCH
    # Already exited.
  end
end
