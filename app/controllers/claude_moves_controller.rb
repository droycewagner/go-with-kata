class ClaudeMovesController < ApplicationController
  def create
    game = Game.find(params[:game_id])
    game.request_claude_move!
    redirect_to game
  rescue Go::IllegalMove, Claude::Error => e
    redirect_to game, alert: "Claude can't move: #{e.message}"
  end
end
