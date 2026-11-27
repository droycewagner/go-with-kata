class MovesController < ApplicationController
  def create
    game = Game.find(params[:game_id])
    game.play!(params.expect(:coordinate))
    game.continue!
    redirect_to game
  rescue Go::IllegalMove => e
    redirect_to game, alert: "Illegal move: #{e.message}"
  end
end
