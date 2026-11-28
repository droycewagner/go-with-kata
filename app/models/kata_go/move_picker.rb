module KataGo
  # Plays a move for a KataGo player, recording KataGo's evaluation of the
  # position. "katago" plays KataGo's top choice; a human-like player such as
  # "katago_10k" plays like a human of that rank, using the human SL model
  # (KataGo's docs/Analysis_Engine.md, "Human-like play").
  class MovePicker
    # Ranks offered as human-like players; the model knows 20k to 9d.
    HUMAN_RANKS = %w[1d 10k].freeze

    def self.players = [ "katago", *HUMAN_RANKS.map { |rank| "katago_#{rank}" } ]

    # Human-like players need the human SL model (config.x.katago.human_model).
    def self.human_model? = Rails.configuration.x.katago.human_model.present?

    def self.max_duration
      Rails.configuration.x.katago.timeout! + 10.seconds
    end

    def initialize(game, player: "katago", engine: Engine.new, random: Random.new)
      @game = game
      @player = player
      @rank = player[/\Akatago_(.+)\z/, 1]
      @engine = engine
      @random = random
    end

    def play!
      number = @game.moves.size + 1 # the move it's choosing
      analysis = @rank ? human_analysis : @game.katago_analysis(engine: @engine, visits: Rails.configuration.x.katago.max_visits!)
      best = analysis.fetch("moveInfos").min_by { |info| info["order"] }
      raise Failed, "KataGo suggested no moves" unless best

      # KataGo's own search decides when to pass: the human model can pass
      # too early, since some recorded games omit the final passes.
      move = @rank && !best["move"].casecmp?("pass") ? human_move(analysis) : best["move"]
      @game.play!(move, player: @player, evaluation: evaluation(analysis, move), number: number)
    end

    private

    # KataGo's evaluation of the position after the move, from black's side.
    # For its own move that's the search's overall verdict; a human-like move
    # may be another one, so use that move's own result, or none if KataGo
    # didn't search it.
    def evaluation(analysis, move)
      info = @rank ? analysis["moveInfos"].find { |i| i["move"] == move } : analysis.fetch("rootInfo")
      { "win_rate" => info["winrate"].round(3), "score_lead" => info["scoreLead"].round(1) } if info
    end

    def human_analysis
      @engine.analyze(@game, max_visits: Rails.configuration.x.katago.max_visits!, human_profile: "rank_#{@rank}")
    end

    # A move drawn at random in proportion to the human model's predictions,
    # which is how it best imitates the rank. The policy lists points row by
    # row from the top-left, then pass; illegal points are -1.
    def human_move(analysis)
      policy = analysis["humanPolicy"] or raise Failed, "the human-like model isn't loaded (see KATAGO_HUMAN_MODEL)"
      size = @game.board_size
      candidates = policy.first(size * size).each_with_index.select { |weight, _| weight.positive? }
      raise Failed, "the human-like model suggested no moves" if candidates.empty?

      target = @random.rand * candidates.sum(&:first)
      _, index = candidates.find { |weight, _| (target -= weight) <= 0 } || candidates.last
      Go::Coordinate.to_s([ index % size, size - 1 - index / size ])
    end
  end
end
