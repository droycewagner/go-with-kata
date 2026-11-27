module KataGo
  # Counts a finished game. KataGo's ownership estimate decides which stones
  # are dead; Go::Score does the counting.
  class Scorer
    # A stone is dead if KataGo is at least this sure the other side owns its
    # point (ownership runs from -1, white's, to 1, black's).
    DEAD_THRESHOLD = 0.5

    def initialize(game, engine: Engine.new)
      @game = game
      @engine = engine
    end

    def score!
      board = @game.board
      answer = @engine.analyze(@game, max_visits: Rails.configuration.x.katago.scoring_visits!, include_ownership: true)
      ownership = ownership_by_point(answer.fetch("ownership"))
      score = Go::Score.new(board, dead_stones: dead_stones(board, ownership), komi: @game.komi)
      @game.with_lock do # only while still scoring: another job may have finished
        @game.update!(status: :finished, result: score.result, score: score.to_h) if @game.scoring?
      end
    end

    private

    # KataGo lists ownership row by row, starting at the top-left corner.
    def ownership_by_point(values)
      size = @game.board_size
      values.each_with_index.to_h { |value, i| [ [ i % size, size - 1 - i / size ], value ] }
    end

    def dead_stones(board, ownership)
      ownership.select do |point, value|
        case board.at(point)
        when :black then value <= -DEAD_THRESHOLD
        when :white then value >= DEAD_THRESHOLD
        end
      end.keys
    end
  end
end
