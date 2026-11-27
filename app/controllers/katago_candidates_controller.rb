class KatagoCandidatesController < ApplicationController
  def create
    game = Game.find(params[:game_id])
    game.post_katago_candidates!
    redirect_to game
  rescue Go::IllegalMove, KataGo::Error => e
    redirect_to game, alert: "Can't ask KataGo: #{e.message}"
  end
end
