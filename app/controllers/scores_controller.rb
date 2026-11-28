class ScoresController < ApplicationController
  def create
    game = Game.find(params[:game_id])
    game.request_score!
    redirect_to game
  rescue Game::NotAllowed => e
    redirect_to game, alert: "Can't count the score: #{e.message}"
  end
end
