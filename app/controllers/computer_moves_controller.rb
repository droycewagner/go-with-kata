class ComputerMovesController < ApplicationController
  def create
    game = Game.find(params[:game_id])
    player = params.expect(:player).presence_in(Game::COMPUTER_PLAYERS) or raise ActionController::BadRequest
    game.request_move!(player)
    redirect_to game
  rescue Go::IllegalMove, Claude::Error => e
    redirect_to game, alert: "#{Move::PLAYER_NAMES[player]} can't move: #{e.message}"
  end
end
