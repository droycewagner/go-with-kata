module Claude
  # Asks Claude for the next move and plays it. The prompt includes KataGo's
  # analysis of the position as context. An illegal suggestion is sent back
  # with the reason, up to MAX_ATTEMPTS times in all.
  class MovePicker
    MAX_ATTEMPTS = 3
    MAX_COMMENT_LENGTH = 500
    KATAGO_CANDIDATES = 5

    SYSTEM_PROMPT = <<~TEXT.squish
      You are playing a game of Go. Columns are letters from the left, skipping
      I; rows are numbers with 1 at the bottom. Give your move as a coordinate
      such as "D4", or "pass". In "comment", say a sentence or two to your
      opponent about the move.
    TEXT

    SCHEMA = {
      type: "object",
      properties: {
        move: { type: "string" },
        comment: { type: "string" }
      },
      required: %w[move comment],
      additionalProperties: false
    }.freeze

    class NoLegalMove < Claude::Error; end

    # The longest a turn can legitimately take, after which its lock expires.
    def self.max_duration
      MAX_ATTEMPTS * Rails.configuration.x.claude.timeout! + 30.seconds
    end

    def initialize(game, cli: Cli.new, engine: KataGo::Engine.new)
      @game = game
      @cli = cli
      @engine = engine
    end

    def play!
      analysis = katago_analysis
      rejected = []

      MAX_ATTEMPTS.times do
        reply = @cli.call(prompt(rejected, analysis), system_prompt: SYSTEM_PROMPT, schema: SCHEMA, purpose: "move", game: @game)
        move = reply["move"].to_s.strip

        # Only an illegal move earns a retry; Game#play! can also refuse for
        # reasons Claude can't fix (e.g. the game ended meanwhile).
        begin
          @game.board.play(@game.next_color, move)
        rescue Go::IllegalMove => e
          rejected << [ move, e.message ]
          next
        end

        return @game.play!(move, player: "claude", comment: reply["comment"].to_s.squish.truncate(MAX_COMMENT_LENGTH))
      end

      raise NoLegalMove, "it suggested #{MAX_ATTEMPTS} illegal moves (#{rejected.map(&:first).join(", ")})"
    end

    def prompt(rejected = [], analysis = nil)
      board = @game.board
      color = @game.next_color

      <<~TEXT
        Board: #{@game.board_size}x#{@game.board_size}. Japanese rules (territory scoring), komi #{@game.komi}.
        Captures so far: black #{board.captures[:black]}, white #{board.captures[:white]}.
        Moves so far: #{move_list}

        Current position (X = black, O = white):
        #{diagram(board)}
        #{katago_notes(analysis, color)}
        You are playing #{color}. Choose #{color}'s next move.
        #{rejection_notes(rejected)}
      TEXT
    end

    private

    # Context only; Claude plays without it if KataGo is unavailable.
    def katago_analysis
      @engine.analyze(@game)
    rescue KataGo::Error => e
      Rails.logger.warn("Claude will move without KataGo's analysis: #{e.message}")
      nil
    end

    # KataGo reports from black's point of view; restate it for the player
    # to move.
    def katago_notes(analysis, color)
      return "" unless analysis

      candidates = Array(analysis["moveInfos"])
        .select { |info| info["move"] && info["winrate"] && info["scoreLead"] }
        .sort_by { |info| info["order"] }.first(KATAGO_CANDIDATES)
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

    def rejection_notes(rejected)
      return "" if rejected.empty?

      "These moves were rejected; choose a different one:\n" +
        rejected.map { |move, reason| "- #{move.inspect}: #{reason}" }.join("\n")
    end
  end
end
