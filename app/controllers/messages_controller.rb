class MessagesController < ApplicationController
  def create
    game = Game.find(params[:game_id])
    game.chat!(params.expect(message: [ :body ])[:body])
    redirect_to game
  rescue Game::NotAllowed, Claude::Error => e
    redirect_to game, alert: "Can't send that: #{e.message}"
  rescue ActiveRecord::RecordInvalid => e
    redirect_to game, alert: "Can't send that: #{e.record.errors.full_messages.to_sentence.downcase_first}"
  end
end
