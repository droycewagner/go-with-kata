class AdviceController < ApplicationController
  def create
    game = Game.find(params[:game_id])
    game.request_advice!
    redirect_to game
  rescue Game::NotAllowed, Claude::Error => e
    redirect_to game, alert: "Can't ask Claude: #{e.message}"
  end
end
