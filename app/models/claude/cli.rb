require "tmpdir"

module Claude
  # Runs `claude -p` with no tools and no session, and returns its plain-text
  # reply, yielding the reply so far each time more of it arrives.
  class Cli
    def initialize(config = Rails.configuration.x.claude)
      @config = config
    end

    def stream(prompt, system_prompt:, purpose:, game: nil)
      ClaudeCall.check_rate_limit!
      # Logged before it runs, so in-flight calls count toward the hourly limit.
      record = ClaudeCall.create!(purpose: purpose, game: game)
      started = monotonic_now

      text = +""
      output = run(arguments(system_prompt), prompt) do |line|
        event = JSON.parse(line) rescue next
        delta = event.dig("event", "delta") if event["type"] == "stream_event"
        next unless delta&.dig("type") == "text_delta"

        text << delta["text"]
        yield text if block_given?
      end
      result = parse_result(output)
      record.update!(cost_usd: result["total_cost_usd"], api_duration_ms: result["duration_api_ms"])
      result["result"].to_s
    rescue Error => e
      record&.update!(error: e.message)
      raise
    ensure
      record&.update!(duration_ms: ((monotonic_now - started) * 1000).round) if started
    end

    private

    def arguments(system_prompt)
      [
        *Array(@config.command!),
        "--print",
        "--tools", "",
        "--strict-mcp-config",
        "--disable-slash-commands",
        "--no-session-persistence",
        "--setting-sources", "project", # not the owner's own settings and hooks
        "--model", @config.model!,
        *([ "--effort", @config.effort ] if @config.effort.present?),
        "--max-budget-usd", @config.max_budget_usd!.to_s,
        "--system-prompt", system_prompt,
        "--output-format", "stream-json", "--verbose", "--include-partial-messages"
      ]
    end

    # Runs outside the project: the CLI reads every CLAUDE.md from its working
    # directory up, so tmp/claude here added ~15k tokens of this repo's notes
    # to every call (measured).
    def run(args, prompt, &on_line)
      dir = File.join(Dir.tmpdir, "go-with-kata-claude").tap { FileUtils.mkdir_p(it) }
      Subprocess.run(args, input: prompt, timeout: @config.timeout!, chdir: dir, &on_line)
    rescue Subprocess::Timeout
      raise Failed, "Claude didn't answer within #{@config.timeout!.inspect}"
    rescue Errno::ENOENT
      raise Failed, "couldn't run #{Array(@config.command!).first.inspect}; is the Claude CLI installed?"
    end

    # The "result" event, which isn't the last line: a session event follows it.
    def parse_result(output)
      line = output.stdout.lines.reverse.find { |l| (JSON.parse(l)["type"] rescue nil) == "result" }
      raise Failed, output.stderr.lines.first&.strip.presence || "the Claude CLI exited with status #{output.status.exitstatus}" unless line

      result = JSON.parse(line)
      raise Failed, result["result"].presence || "the Claude CLI failed" if !output.status.success? || result["is_error"]

      result
    end

    def monotonic_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
