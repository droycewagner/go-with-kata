module KataGo
  # Plays KataGo's top choice, recording its evaluation of the position.
  class MovePicker
    def self.max_duration
      Rails.configuration.x.katago.timeout! + 10.seconds
    end

    def initialize(game, engine: Engine.new)
      @game = game
      @engine = engine
    end

    def play!
      analysis = @game.katago_analysis(engine: @engine)
      best = analysis.fetch("moveInfos").min_by { |info| info["order"] }
      raise Failed, "KataGo suggested no moves" unless best

      root = analysis.fetch("rootInfo")
      @game.play!(best["move"], player: "katago",
        evaluation: { "win_rate" => root["winrate"].round(3), "score_lead" => root["scoreLead"].round(1) })
    end
  end
end
