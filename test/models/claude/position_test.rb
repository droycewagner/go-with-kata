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

  test "gives KataGo's verdict on the whole position before its candidates" do
    game = Game.create!
    analysis = { "rootInfo" => { "winrate" => 0.3, "scoreLead" => -2.0, "visits" => 407 },
                 "moveInfos" => [ { "order" => 0, "move" => "E5", "winrate" => 0.31, "scoreLead" => -1.8, "visits" => 106, "pv" => %w[E5 C3] } ] }
    text = Claude::Position.new(game, analysis: analysis).to_s

    assert_includes text, "KataGo (a strong Go engine) analyzed this position with 407 visits; " \
      "overall, win rate 30%, trails by 2 points. Its top candidates for black"
    assert_includes text, "1. E5: win rate 31%, trails by 1.8 points; likely continuation E5 C3 (106 visits)"
  end
end
