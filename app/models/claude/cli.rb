module Claude
  # Runs `claude -p` with no tools, no session, and a JSON schema for the
  # reply, and returns the parsed structured output as a Hash.
  class Cli
    def initialize(config = Rails.configuration.x.claude)
      @config = config
    end

    def call(prompt, system_prompt:, schema:, purpose:, game: nil)
      ClaudeCall.check_rate_limit!
      record = ClaudeCall.create!(purpose: purpose, game: game)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      result = parse(run(arguments(system_prompt, schema), prompt))
      record.update!(cost_usd: result["total_cost_usd"], api_duration_ms: result["duration_api_ms"])
      result.fetch("structured_output")
    rescue Error => e
      record&.update!(error: e.message)
      raise
    ensure
      record&.update!(duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round) if started
    end

    private

    def arguments(system_prompt, schema)
      [
        *Array(@config.command!),
        "--print",
        "--output-format", "json",
        "--tools", "",
        "--strict-mcp-config",
        "--disable-slash-commands",
        "--no-session-persistence",
        "--model", @config.model!,
        *([ "--effort", @config.effort ] if @config.effort.present?),
        "--max-budget-usd", @config.max_budget_usd!.to_s,
        "--system-prompt", system_prompt,
        "--json-schema", schema.to_json
      ]
    end

    # Runs in tmp/claude so the CLI doesn't pick up this project's CLAUDE.md
    # or settings.
    def run(args, prompt)
      dir = Rails.root.join("tmp/claude").tap(&:mkpath)
      Subprocess.run(args, input: prompt, timeout: @config.timeout!, chdir: dir)
    rescue Subprocess::Timeout
      raise Failed, "Claude didn't answer within #{@config.timeout!.inspect}"
    rescue Errno::ENOENT
      raise Failed, "couldn't run #{Array(@config.command!).first.inspect}; is the Claude CLI installed?"
    end

    def parse(output)
      result = JSON.parse(output.stdout)
      if !output.status.success? || result["is_error"]
        raise Failed, result["result"].presence || "the Claude CLI failed"
      end
      raise Failed, "Claude's reply didn't match the expected format" unless result["structured_output"].is_a?(Hash)

      result
    rescue JSON::ParserError
      raise Failed, output.stderr.lines.first&.strip.presence || "the Claude CLI exited with status #{output.status.exitstatus}"
    end
  end
end
