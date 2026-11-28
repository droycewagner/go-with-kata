module Claude
  # Runs `claude -p` with no tools and no session. `call` returns a reply
  # checked against a JSON schema, as a Hash; `stream` returns plain text and
  # yields it as it's written.
  class Cli
    def initialize(config = Rails.configuration.x.claude)
      @config = config
    end

    def call(prompt, system_prompt:, schema:, purpose:, game: nil, effort: @config.effort)
      logged(purpose, game) do
        args = [ *arguments(system_prompt, effort), "--output-format", "json", "--json-schema", schema.to_json ]
        result = parse_result(run(args, prompt))
        raise Failed, "Claude's reply didn't match the expected format" unless result["structured_output"].is_a?(Hash)

        [ result, result["structured_output"] ]
      end
    end

    # Yields the reply so far each time more of it arrives.
    def stream(prompt, system_prompt:, purpose:, game: nil, effort: @config.effort)
      logged(purpose, game) do
        args = [ *arguments(system_prompt, effort), "--output-format", "stream-json", "--verbose", "--include-partial-messages" ]
        text = +""
        output = run(args, prompt) do |line|
          event = JSON.parse(line) rescue next
          delta = event.dig("event", "delta") if event["type"] == "stream_event"
          next unless delta&.dig("type") == "text_delta"

          text << delta["text"]
          yield text
        end
        result = parse_result(output, stream: true)
        [ result, result["result"].to_s ]
      end
    end

    private

    # Logs the call (before it runs, so in-flight calls count toward the
    # hourly limit) and returns the block's reply. The block returns the
    # CLI's result and the reply.
    def logged(purpose, game)
      ClaudeCall.check_rate_limit!
      record = ClaudeCall.create!(purpose: purpose, game: game)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      result, reply = yield
      record.update!(cost_usd: result["total_cost_usd"], api_duration_ms: result["duration_api_ms"])
      reply
    rescue Error => e
      record&.update!(error: e.message)
      raise
    ensure
      record&.update!(duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round) if started
    end

    def arguments(system_prompt, effort)
      [
        *Array(@config.command!),
        "--print",
        "--tools", "",
        "--strict-mcp-config",
        "--disable-slash-commands",
        "--no-session-persistence",
        "--model", @config.model!,
        *([ "--effort", effort ] if effort.present?),
        "--max-budget-usd", @config.max_budget_usd!.to_s,
        "--system-prompt", system_prompt
      ]
    end

    # Runs in tmp/claude so the CLI doesn't pick up this project's CLAUDE.md
    # or settings.
    def run(args, prompt, &on_line)
      dir = Rails.root.join("tmp/claude").tap(&:mkpath)
      Subprocess.run(args, input: prompt, timeout: @config.timeout!, chdir: dir, &on_line)
    rescue Subprocess::Timeout
      raise Failed, "Claude didn't answer within #{@config.timeout!.inspect}"
    rescue Errno::ENOENT
      raise Failed, "couldn't run #{Array(@config.command!).first.inspect}; is the Claude CLI installed?"
    end

    # The CLI's result: its whole output with --output-format json, or the
    # "result" event with stream-json (not the last line: a session event
    # follows it).
    def parse_result(output, stream: false)
      json = stream ? output.stdout.lines.reverse.find { |line| (JSON.parse(line)["type"] rescue nil) == "result" }.to_s : output.stdout
      result = JSON.parse(json)
      if !output.status.success? || result["is_error"]
        raise Failed, result["result"].presence || "the Claude CLI failed"
      end

      result
    rescue JSON::ParserError
      raise Failed, output.stderr.lines.first&.strip.presence || "the Claude CLI exited with status #{output.status.exitstatus}"
    end
  end
end
