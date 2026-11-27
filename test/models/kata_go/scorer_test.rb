require "test_helper"

class KataGo::ScorerTest < ActiveSupport::TestCase
  # The fake KataGo gives white the top four rows and black the rest, so a
  # black stone near the top is dead. Reading the rows upside down would
  # leave it alive and give black the whole board.
  test "uses KataGo's ownership to find dead stones, reading rows from the top" do
    game = Game.create!
    %w[E8 pass pass].each { |move| game.play!(move) }
    with_fake_katago("score") { KataGo::Scorer.new(game).score! }

    assert game.finished?
    assert_equal [ "E8" ], game.score["dead_stones"]
    assert_equal "White wins by 7.5", game.result # 1 prisoner + 6.5 komi
  end
end
