module Claude
  # Describes a game's current position for a prompt: rules, moves, a board
  # diagram, and KataGo's top candidates for the player to move (context
  # only; left out if KataGo is unavailable).
  class Position
    KATAGO_CANDIDATES = 5

    def self.with_analysis(game, engine: KataGo::Engine.new)
      new(game, analysis: game.katago_analysis(engine: engine))
    rescue KataGo::Error => e
      Rails.logger.warn("Describing the position without KataGo's analysis: #{e.message}")
      new(game)
    end

    def initialize(game, analysis: nil)
      @game = game
      @analysis = analysis
    end

    def color = @game.next_color

    # The moves KataGo suggested for the player to move, best first.
    def katago_moves = candidates.map { |info| info["move"] }

    def to_s
      board = @game.board

      <<~TEXT
        Board: #{@game.board_size}x#{@game.board_size}. Japanese rules (territory scoring), komi #{@game.komi}.
        Captures so far: black #{board.captures[:black]}, white #{board.captures[:white]}.
        Moves so far: #{move_list}

        Current position (X = black, O = white):
        #{diagram(board)}
        #{katago_notes}
      TEXT
    end

    private

    def move_list
      return "none" if @game.moves.empty?

      @game.moves.map { |m| "#{m.number}. #{m.color} #{m.coordinate}" }.join(", ")
    end

    def diagram(board)
      letters = Go::Coordinate::LETTERS.first(board.size).join(" ")
      rows = board.to_s.lines.each_with_index.map do |line, i|
        format("%2d %s", board.size - i, line.chomp)
      end
      [ "   #{letters}", *rows ].join("\n")
    end

    # KataGo reports from black's point of view; restate it for the player
    # to move.
    def candidates
      Array(@analysis&.dig("moveInfos"))
        .select { |info| info["move"] && info["winrate"] && info["scoreLead"] }
        .sort_by { |info| info["order"] }.first(KATAGO_CANDIDATES)
    end

    def katago_notes
      return "" if candidates.empty?

      lines = candidates.each_with_index.map do |info, i|
        win_rate = color == "black" ? info["winrate"] : 1 - info["winrate"]
        lead = (color == "black" ? info["scoreLead"] : -info["scoreLead"]).round(1)
        standing = lead.zero? ? "even score" : "#{lead.positive? ? "leads" : "trails"} by #{lead.abs} points"
        "#{i + 1}. #{info["move"]}: win rate #{(win_rate * 100).round}%, #{standing}; " \
          "likely continuation #{Array(info["pv"]).first(6).join(" ")} (#{info["visits"]} visits)"
      end

      "\nKataGo (a strong Go engine) analyzed this position. Its top candidates for #{color}, " \
        "with win rate and score from #{color}'s point of view:\n#{lines.join("\n")}\n"
    end
  end
end
