class ClaudeMoveJob < ApplicationJob
  def perform(game)
    Claude::MovePicker.new(game).play!
    game.finish_claude_turn!
  rescue Claude::Error => e
    game.finish_claude_turn!(error: e.message)
  rescue StandardError => e
    game.finish_claude_turn!(error: "something went wrong (#{e.class})")
    raise
  end
end
