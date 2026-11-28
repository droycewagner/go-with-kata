# Claude's reply to the player's message, or with no message, its read on
# the position (Ask Claude).
class ClaudeReplyJob < ApplicationJob
  def perform(game, message = nil)
    take_turn(game, message ? "reply" : "answer") do
      chat = Claude::Chat.new(game)
      message ? chat.reply_to!(message) : chat.advise!
    end
  end
end
