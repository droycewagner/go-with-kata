require "test_helper"

class Claude::PositionTest < ActiveSupport::TestCase
  test "mentions a handicap and shows its stones on the board" do
    game = Game.create!(handicap: 2, komi: 0.5)
    text = Claude::Position.new(game).to_s

    assert_includes text, "Handicap: 2 black stones (G7, C3) placed before the first move; white moved first."
    assert_includes text, " 7 . . . . . . X . ."
  end

  test "says nothing about a handicap in an even game" do
    assert_not_includes Claude::Position.new(Game.create!).to_s, "Handicap"
  end
end
