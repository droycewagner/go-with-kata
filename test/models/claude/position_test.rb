require "test_helper"

class Claude::PositionTest < ActiveSupport::TestCase
  test "mentions a handicap and shows its stones on the board" do
    game = Game.create!(handicap: 2, komi: 0.5)
    text = Claude::Position.new(game).to_s

    assert_includes text, "Handicap: 2 black stones (G7, C3) placed before the first move; white moves first."
    assert_includes text, " 7 . . . . . . X . ."
  end

  test "says nothing about a handicap in an even game" do
    assert_not_includes Claude::Position.new(Game.create!).to_s, "Handicap"
  end

  test "lists only the most recent moves of a long game" do
    game = Game.create!(board_size: 19)
    coordinates = Go::Coordinate::LETTERS.first(19).product((1..2).to_a).map { |letter, row| "#{letter}#{row}" }
    coordinates.first(32).each { game.play!(it) }

    text = Claude::Position.new(game).to_s
    assert_includes text, "Moves so far: 32; the last 30: 3. black B1, 4. white B2,"
    assert_includes text, "32. white Q2\n"
    assert_not_includes text, "1. black A1"
  end
end
