require "test_helper"

class KataGo::ScorerTest < ActiveSupport::TestCase
  test "scores the game from KataGo's ownership, reading rows from the top" do
    game = Game.create!(status: :scoring)
    with_fake_katago("score") { KataGo::Scorer.new(game).score! }

    assert game.finished?
    assert_equal "Black wins by 2.5", game.result # 45 points vs 36 + 6.5 komi
    assert_includes game.score["territory"]["white"], "A9"
    assert_includes game.score["territory"]["black"], "A1"
  end
end
