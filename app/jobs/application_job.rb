class ApplicationJob < ActiveJob::Base
  private

  # A computer's turn (KataGo moving, Claude answering), run while it holds
  # the game's turn lock. However the work ends, the lock is released and a
  # failure is shown; after success KataGo moves next if it's its turn
  # (including a seat it was given while this turn held the lock).
  def take_turn(game, action)
    yield
    game.finish_turn!
    game.continue!
  rescue Claude::Error, KataGo::Error, Game::NotAllowed, Go::IllegalMove => e
    game.finish_turn!(error: e.message, action: action)
  rescue StandardError => e
    game.finish_turn!(error: "something went wrong (#{e.class})", action: action)
    raise
  end
end
