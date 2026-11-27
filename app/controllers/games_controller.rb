class GamesController < ApplicationController
  def index
    @games = Game.includes(:moves).order(created_at: :desc)
  end

  def create
    game = Game.create!
    redirect_to game
  end

  def show
    @game = Game.includes(:moves).find(params[:id])
    @board = @game.board
  end
end
