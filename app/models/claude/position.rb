module Claude
  # Describes a game's current position for a prompt: rules, moves, a board
  # diagram, and KataGo's top candidates for the player to move (context
  # only; left out if KataGo is unavailable).
  class Position
    KATAGO_CANDIDATES = 5
    # The diagram shows the whole position; the list gives the recent play,
    # and a 19x19 game's full list would add thousands of tokens.
    RECENT_MOVES = 30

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
    def katago_moves = candidates.map { |candidate| candidate["move"] }

    def to_s
      board = @game.board

      <<~TEXT
        Board: #{@game.board_size}x#{@game.board_size}. Japanese rules (territory scoring), komi #{@game.komi}.
        #{handicap_note}Captures so far: black #{board.captures[:black]}, white #{board.captures[:white]}.
        #{move_list}

        Current position (X = black, O = white):
        #{diagram(board)}
        #{ownership_notes(board)}#{katago_notes}
      TEXT
    end

    private

    def handicap_note
      return "" if @game.handicap.zero?

      "Handicap: #{@game.handicap} black stones (#{@game.handicap_stones.join(", ")}) " \
        "placed before the first move; white moves first.\n"
    end

    def move_list
      return "Moves so far: none" if @game.moves.empty?

      recent = @game.moves.last(RECENT_MOVES).map { |m| "#{m.number}. #{m.color} #{m.coordinate}" }.join(", ")
      if @game.moves.size > RECENT_MOVES
        "Moves so far: #{@game.moves.size}; the last #{RECENT_MOVES}: #{recent}"
      else
        "Moves so far: #{recent}"
      end
    end

    def diagram(board) = labelled(board.to_s.lines.map(&:chomp), board.size)

    # Rows of symbols, top row first, with the coordinates around them.
    def labelled(rows, size)
      letters = Go::Coordinate::LETTERS.first(size).join(" ")
      [ "   #{letters}", *rows.each_with_index.map { |row, i| format("%2d %s", size - i, row) } ].join("\n")
    end

    # KataGo's estimate of who will own each point, as a second diagram, and
    # the stones it expects to die (the threshold scoring uses).
    def ownership_notes(board)
      values = @analysis&.dig("ownership") or return ""
      ownership = KataGo::Ownership.by_point(values, board.size)
      rows = (board.size - 1).downto(0).map do |y|
        (0...board.size).map { |x| owner_symbol(ownership[[ x, y ]]) }.join(" ")
      end
      dead = KataGo::Ownership.dead_stones(board, ownership).group_by { |point| board.at(point) }
      dead_note = %i[black white].filter_map do |color|
        "#{color} #{dead[color].map { Go::Coordinate.to_s(it) }.sort.join(", ")}" if dead[color]
      end

      "\nKataGo's estimate of who will own each point at the end, assuming good play from here " \
        "with #{color} to move (B = black, W = white, lowercase = leaning that way, . = undecided). " \
        "A stone on a point the other side owns is expected to be captured:\n#{labelled(rows, board.size)}\n" \
        "#{"Stones KataGo expects to be captured: #{dead_note.join("; ")}.\n" if dead_note.any?}"
    end

    def owner_symbol(value)
      if value >= 0.6 then "B"
      elsif value >= 0.25 then "b"
      elsif value <= -0.6 then "W"
      elsif value <= -0.25 then "w"
      else "."
      end
    end

    def candidates
      @candidates ||= KataGo::Candidates.top(@analysis, color: color, limit: KATAGO_CANDIDATES)
    end

    def points(n) = "#{Go::Score.format_points(n)} #{"point".pluralize(n)}"

    def katago_notes
      return "" if candidates.empty?

      lines = candidates.each_with_index.map do |candidate, i|
        "#{i + 1}. #{candidate["move"]}: #{evaluation(candidate)}; " \
          "likely continuation #{candidate["line"].join(" ")} (#{candidate["visits"]} visits)"
      end
      overall = KataGo::Candidates.position(@analysis, color: color)

      "\nKataGo (a strong Go engine) analyzed this position" \
        "#{" with #{overall["visits"]} visits; overall, #{evaluation(overall)}" if overall&.dig("visits")}. " \
        "Its top candidates for #{color}, with win rate and score from #{color}'s point of view:\n#{lines.join("\n")}\n"
    end

    # "win rate 62%, leads by 1.5 points", for the player to move.
    def evaluation(entry)
      lead = entry["score_lead"]
      standing = lead.zero? ? "even score" : "#{lead.positive? ? "leads" : "trails"} by #{points(lead.abs)}"
      "win rate #{(entry["win_rate"] * 100).round}%, #{standing}"
    end
  end
end
