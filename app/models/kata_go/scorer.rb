module KataGo
  # Counts a finished game. KataGo's ownership estimate decides which stones
  # are dead; Go::Score does the counting.
  class Scorer
    def initialize(game, engine: Engine.new)
      @game = game
      @engine = engine
    end

    def score!
      board = @game.board
      answer = @engine.analyze(@game, max_visits: Rails.configuration.x.katago.scoring_visits!, include_ownership: true)
      ownership = Ownership.by_point(answer.fetch("ownership"), @game.board_size)
      score = Go::Score.new(board, dead_stones: Ownership.dead_stones(board, ownership), komi: @game.komi)
      @game.with_lock do # only while still scoring: another job may have finished
        @game.update!(status: :finished, result: score.result, score: score.to_h) if @game.scoring?
      end
    end
  end
end
