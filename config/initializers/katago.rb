Rails.application.configure do
  config.x.katago.command = ENV.fetch("KATAGO_COMMAND", "katago")
  config.x.katago.model = ENV.fetch("KATAGO_MODEL") { Dir.glob("/opt/homebrew/share/katago/kata1-*.bin.gz").max }
  # KataGo's human SL model, for human-like players ("KataGo 10k"); optional.
  # In storage/, not next to the model above: that directory is inside the
  # Homebrew package and is replaced when KataGo is upgraded.
  # Only if the file exists: KataGo won't start at all with a bad path.
  human_model = ENV.fetch("KATAGO_HUMAN_MODEL") { Rails.root.join("storage/katago/b18c384nbt-humanv0.bin.gz").to_s }
  if File.exist?(human_model)
    config.x.katago.human_model = human_model
  elsif ENV["KATAGO_HUMAN_MODEL"]
    warn "KATAGO_HUMAN_MODEL: no file at #{human_model}; human-like KataGo players are off"
  end
  config.x.katago.config = Rails.root.join("config/katago/analysis.cfg").to_s
  config.x.katago.max_visits = 100      # per move: ~1s, still far beyond human strength on 9x9
  # Ask KataGo and Claude's context, by board size. A 19x19 position has many
  # good moves, so 100 visits leave the candidates after the first with only
  # a few each; 400 take ~2.5s there.
  config.x.katago.analysis_visits = { 9 => 100, 13 => 100, 19 => 400 }
  config.x.katago.scoring_visits = 400  # once per game, where accuracy matters more
  config.x.katago.timeout = 30.seconds
end

# KataGo::Server keeps a KataGo process running; stop it when the app exits
# or reloads code, so no orphaned process is left behind.
Rails.application.reloader.before_class_unload { KataGo::Server.stop }
at_exit { KataGo::Server.stop if defined?(KataGo::Server) }
