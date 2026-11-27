class ScoreGameJob < ApplicationJob
  def perform(game)
    KataGo::Scorer.new(game).score!
  rescue KataGo::Error => e
    game.scoring_failed!("KataGo couldn't count the score: #{e.message}")
  rescue StandardError => e
    game.scoring_failed!("Counting the score failed (#{e.class})")
    raise
  end
end
