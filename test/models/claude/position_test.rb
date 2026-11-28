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

  test "shows KataGo's ownership estimate and the stones it expects to be captured" do
    game = Game.create!
    %w[E5 D5 pass F5].each { game.play!(it) } # white D5 and F5 flank black E5
    # Black owns the bottom half and the D5 stone's point; white the top half.
    values = Array.new(81) { |i| i < 36 ? -0.9 : 0.9 }
    values[4 * 9 + 3] = 0.8  # D5: white's stone on black's point
    values[4 * 9 + 5] = -0.3 # F5: leaning white
    values[4 * 9 + 6] = 0.1  # G5: undecided
    text = Claude::Position.new(game, analysis: { "ownership" => values }).to_s

    assert_includes text, "KataGo's estimate of who will own each point at the end, assuming good play from here with black to move"
    assert_includes text, " 6 W W W W W W W W W\n 5 B B B B B w . B B\n"
    assert_includes text, "Stones KataGo expects to be captured: white D5.\n"
  end

  test "leaves out the ownership estimate without one" do
    assert_not_includes Claude::Position.new(Game.create!, analysis: { "moveInfos" => [] }).to_s, "own each point"
  end
end
