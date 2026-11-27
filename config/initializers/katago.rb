Rails.application.configure do
  config.x.katago.command = ENV.fetch("KATAGO_COMMAND", "katago")
  config.x.katago.model = ENV.fetch("KATAGO_MODEL") { Dir.glob("/opt/homebrew/share/katago/kata1-*.bin.gz").max }
  config.x.katago.config = Rails.root.join("config/katago/analysis.cfg").to_s
  config.x.katago.max_visits = 200
  config.x.katago.timeout = 30.seconds
end
