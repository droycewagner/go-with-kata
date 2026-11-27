class ComputerMoveJob < ApplicationJob
  def perform(game, player)
    Game.move_picker(player).new(game).play!
    game.finish_turn!
    game.continue!(pause: Game::AUTOPLAY_PAUSE)
  rescue Claude::Error, KataGo::Error, Go::IllegalMove => e # IllegalMove: e.g. the game ended meanwhile
    game.finish_turn!(error: e.message)
  rescue StandardError => e
    game.finish_turn!(error: "something went wrong (#{e.class})")
    raise
  end
end
