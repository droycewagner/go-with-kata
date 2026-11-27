module Claude
  # Asks Claude for the next move and plays it. An illegal suggestion is sent
  # back with the reason, up to MAX_ATTEMPTS times in all.
  class MovePicker
    MAX_ATTEMPTS = 3
    MAX_COMMENT_LENGTH = 500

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

    def initialize(game, cli: Cli.new)
      @game = game
      @cli = cli
    end

    def play!
      rejected = []

      MAX_ATTEMPTS.times do
        reply = @cli.call(prompt(rejected), system_prompt: SYSTEM_PROMPT, schema: SCHEMA, purpose: "move", game: @game)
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

    def prompt(rejected = [])
      board = @game.board
      color = @game.next_color

      <<~TEXT
        Board: #{@game.board_size}x#{@game.board_size}. Japanese rules (territory scoring), komi #{@game.komi}.
        Captures so far: black #{board.captures[:black]}, white #{board.captures[:white]}.
        Moves so far: #{move_list}

        Current position (X = black, O = white):
        #{diagram(board)}

        You are playing #{color}. Choose #{color}'s next move.
        #{rejection_notes(rejected)}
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

    def rejection_notes(rejected)
      return "" if rejected.empty?

      "These moves were rejected; choose a different one:\n" +
        rejected.map { |move, reason| "- #{move.inspect}: #{reason}" }.join("\n")
    end
  end
end
