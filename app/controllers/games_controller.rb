class GamesController < ApplicationController
  def index
    @games = Game.includes(:moves).most_recently_played_first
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
