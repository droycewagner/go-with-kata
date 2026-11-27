require "open3"

module KataGo
  # A long-running `katago analysis` process shared by the app, so queries
  # skip KataGo's ~0.9s startup and GPU warm-up. Started on first use and
  # restarted if it dies or the command changes. Several threads can query at
  # once: answers are matched to queries by id.
  class Server
    STDERR_LINES_KEPT = 20

    @lock = Mutex.new

    class << self
      # Sends the queries and returns KataGo's final answer to each, in order.
      def ask(args, queries, timeout:, chdir:)
        server = @lock.synchronize do
          unless @server&.usable_for?(args)
            @server&.stop
            @server = new(args, chdir: chdir)
          end
          @server
        end
        server.ask(queries, timeout: timeout)
      end

      def stop
        @lock.synchronize do
          @server&.stop
          @server = nil
        end
      end
    end

    def initialize(args, chdir:)
      @args = args
      @owner_pid = Process.pid
      @lock = Mutex.new # guards @answers, @alive, @next_id
      @write_lock = Mutex.new
      @answered = ConditionVariable.new
      @answers = {}
      @next_id = 0
      @alive = true
      @stderr_tail = []
      @stdin, stdout, stderr, @wait = Open3.popen3(*args, chdir: chdir.to_s, pgroup: true)
      @stdout_reader = Thread.new { read_answers(stdout) }
      @stderr_reader = Thread.new { read_errors(stderr) }
    end

    # A forked process (e.g. a Puma worker) needs its own KataGo.
    def usable_for?(args)
      @alive && @args == args && @owner_pid == Process.pid
    end

    def ask(queries, timeout:)
      ids = @lock.synchronize { queries.map { "q#{@next_id += 1}" } }
      send_queries(queries.zip(ids).map { |query, id| query.merge(id: id) })

      deadline = monotonic_now + timeout
      @lock.synchronize do
        until ids.all? { |id| @answers.key?(id) }
          raise Failed, death_message unless @alive

          remaining = deadline - monotonic_now
          if remaining <= 0
            stop
            raise Failed, "KataGo didn't answer within #{timeout.inspect}"
          end
          @answered.wait(@lock, remaining)
        end
        ids.map { |id| @answers.delete(id) }
      end
    end

    # Only the process that started KataGo stops it: a forked worker that
    # inherited this object must not kill its parent's KataGo.
    def stop
      return if @stopped || @owner_pid != Process.pid

      @stopped = true
      @alive = false
      @stdin.close unless @stdin.closed?
      Process.kill("KILL", -@wait.pid)
    rescue Errno::ESRCH, Errno::EPERM
      # Already gone (macOS reports EPERM for an exited process group).
    end

    private

    # Uses its own lock so the reader thread can keep storing answers while a
    # large batch is written; otherwise KataGo's output pipe could fill up and
    # both sides would wait on each other.
    def send_queries(queries)
      raise Failed, death_message unless @alive

      @write_lock.synchronize do
        @stdin.write(queries.map(&:to_json).join("\n") + "\n")
        @stdin.flush
      end
    rescue Errno::EPIPE, IOError
      @alive = false
      raise Failed, death_message
    end

    # Final answers have a rootInfo (or an error); progress reports during a
    # search and warnings are skipped.
    def read_answers(stdout)
      stdout.each_line do |line|
        answer = JSON.parse(line) rescue next
        next if answer["isDuringSearch"] || !(answer.key?("rootInfo") || answer.key?("error"))

        @lock.synchronize do
          @answers[answer["id"]] = answer
          @answered.broadcast
        end
      end
    rescue IOError
      nil
    ensure
      @lock.synchronize do
        @alive = false
        @answered.broadcast
      end
    end

    def read_errors(stderr)
      stderr.each_line do |line|
        @stderr_tail << line.strip
        @stderr_tail.shift if @stderr_tail.size > STDERR_LINES_KEPT
      end
    rescue IOError
      nil
    end

    def death_message
      return "KataGo was restarted while answering (another query timed out)" if @stopped

      @stderr_reader.join(1) # let it collect the last words
      @stderr_tail.last.presence || "KataGo stopped unexpectedly"
    end

    def monotonic_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
