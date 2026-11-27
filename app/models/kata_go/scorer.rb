module KataGo
  # Counts a finished game using KataGo's ownership estimate.
  class Scorer
    def initialize(game, engine: Engine.new)
      @game = game
      @engine = engine
    end

    def score!
      ownership = @engine.analyze(@game, include_ownership: true).fetch("ownership")
      score = Go::Score.new(@game.board, ownership_by_point(ownership), komi: @game.komi)
      @game.update!(status: :finished, result: score.result, score: score.to_h)
    end

    private

    # KataGo lists ownership row by row, starting at the top-left corner.
    def ownership_by_point(values)
      size = @game.board_size
      values.each_with_index.to_h { |value, i| [ [ i % size, size - 1 - i / size ], value ] }
    end
  end
end
