class ResignationsController < ApplicationController
  def create
    game = Game.find(params[:game_id])
    game.resign!
    redirect_to game
  rescue Game::NotAllowed => e
    redirect_to game, alert: "Can't resign: #{e.message}"
  end
end
