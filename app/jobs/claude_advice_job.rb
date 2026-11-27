class ClaudeAdviceJob < ApplicationJob
  def perform(game)
    Claude::Advisor.new(game).answer!
    game.finish_turn!
  rescue Claude::Error, Go::IllegalMove => e
    game.finish_turn!(error: e.message, action: "answer")
  rescue StandardError => e
    game.finish_turn!(error: "something went wrong (#{e.class})", action: "answer")
    raise
  end
end
