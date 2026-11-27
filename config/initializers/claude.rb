Rails.application.configure do
  config.x.claude.command = ENV.fetch("CLAUDE_COMMAND", "claude")
  config.x.claude.model = ENV.fetch("CLAUDE_MODEL", "opus")
  config.x.claude.timeout = 90.seconds
  config.x.claude.max_budget_usd = 0.50
  config.x.claude.max_calls_per_hour = 300
end
