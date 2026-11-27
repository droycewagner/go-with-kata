module KataGo
  # Plays KataGo's top choice, with its evaluation as the comment.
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

      @game.play!(best["move"], player: "katago", comment: evaluation(analysis.fetch("rootInfo")))
    end

    private

    # KataGo reports from black's point of view (reportAnalysisWinratesAs).
    def evaluation(root)
      win_rate = "Black's win rate: #{(root["winrate"] * 100).round}%."
      lead = root["scoreLead"].round(1)
      return "#{win_rate} The score is even." if lead.zero?

      "#{win_rate} #{lead.positive? ? "Black" : "White"} leads by #{Go::Score.format_points(lead.abs)} #{"point".pluralize(lead.abs)}."
    end
  end
end
