class KatagoCandidatesController < ApplicationController
  def create
    game = Game.find(params[:game_id])
    raise Go::IllegalMove, "the game is over" unless game.playing?

    game.post_katago_candidates!
    redirect_to game
  rescue Go::IllegalMove, KataGo::Error => e
    redirect_to game, alert: "Can't ask KataGo: #{e.message}"
  end
end
