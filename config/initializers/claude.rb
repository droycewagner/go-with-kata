Rails.application.configure do
  config.x.claude.command = ENV.fetch("CLAUDE_COMMAND", "claude")
  config.x.claude.model = ENV.fetch("CLAUDE_MODEL", "opus")
  # Low effort: measured as good as the default for chat and Ask Claude, and
  # about twice as quick to start writing. Blank uses the CLI's default. Not
  # CLAUDE_EFFORT: Claude Code sets that in the shells it runs.
  config.x.claude.effort = ENV.fetch("CLAUDE_CHAT_EFFORT", "low")
  config.x.claude.timeout = 90.seconds
  config.x.claude.max_budget_usd = 0.50
  config.x.claude.max_calls_per_hour = 300
end
