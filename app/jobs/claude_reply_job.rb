class ClaudeReplyJob < ApplicationJob
  def perform(message)
    game = message.game
    Claude::Chat.new(game).reply_to!(message)
    game.finish_turn!
    game.continue! # KataGo may have been given the color to move meanwhile
  rescue Claude::Error, Go::IllegalMove => e
    game.finish_turn!(error: e.message, action: "reply")
  rescue StandardError => e
    game.finish_turn!(error: "something went wrong (#{e.class})", action: "reply")
    raise
  end
end
