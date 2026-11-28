class GamesController < ApplicationController
  def index
    @games = Game.most_recently_played_first
  end

  def new
    @game = Game.with_defaults
  end

  def create
    @game = Game.new(game_params)
    @game.komi = Game.default_komi(@game.handicap) if game_params[:komi].blank?

    if @game.save
      @game.continue!
      redirect_to @game
    else
      render :new, status: :unprocessable_entity
    end
  end

  def show
    @game = Game.includes(:moves).find(params[:id])

    respond_to do |format|
      format.html do
        # Playback: ?move=12 shows the position after move 12; no parameter
        # (or the last move) is the live game.
        @shown_move = params.fetch(:move, @game.moves.size).to_i.clamp(0, @game.moves.size)
        @board = @game.board_after(@shown_move)
      end
      format.sgf do
        sgf = Sgf.new(@game)
        send_data sgf.to_s, filename: sgf.filename, type: :sgf
      end
    end
  end

  # Who plays each color; KataGo takes over at once if it's its turn.
  def update
    game = Game.find(params[:id])
    if game.update(params.expect(game: %i[black_player white_player]))
      game.continue!
      redirect_to game
    else
      redirect_to game, alert: game.errors.full_messages.to_sentence
    end
  end

  private

  def game_params
    params.expect(game: %i[board_size handicap komi black_player white_player])
  end
end
