require "test_helper"

class Go::BoardTest < ActiveSupport::TestCase
  # Top row first: X = black, O = white.
  def board(picture)
    rows = picture.lines.map(&:split)
    stones = {}
    rows.each_with_index do |row, i|
      row.each_with_index do |char, x|
        y = rows.size - 1 - i
        stones[[ x, y ]] = { "X" => :black, "O" => :white }[char] if char != "."
      end
    end
    Go::Board.new(rows.size, stones: stones)
  end

  # Black to play C2, capturing B2. White may not immediately retake at B2.
  KO = <<~B
    . . . . .
    . . . . .
    . X O . .
    X O . O .
    . X O . .
  B

  test "playing returns a new board and leaves the old one untouched" do
    before = Go::Board.new(9)
    after = before.play(:black, "E5")

    assert_equal :black, after.at("E5")
    assert before.empty?("E5")
  end

  test "rejects an occupied point" do
    b = Go::Board.new(9).play(:black, "E5")
    assert_raises(Go::IllegalMove, match: /occupied/) { b.play(:white, "E5") }
  end

  test "captures a stone and counts it" do
    b = board(<<~B).play(:black, "B1")
      . . .
      X . .
      O . .
    B

    assert b.empty?("A1")
    assert_equal({ black: 1, white: 0 }, b.captures)
  end

  test "captures a whole group" do
    b = board(<<~B).play(:black, "A1")
      X X .
      O O X
      . X .
    B

    assert b.empty?("A2")
    assert b.empty?("B2")
    assert_equal 2, b.captures[:black]
  end

  test "leaves a group with a liberty on the board" do
    b = board(<<~B).play(:black, "A1")
      X X .
      O O .
      . . .
    B

    assert_equal :white, b.at("A2")
  end

  test "rejects suicide" do
    b = board(<<~B)
      . . .
      X . .
      . X .
    B
    assert_raises(Go::IllegalMove, match: /suicide/) { b.play(:white, "A1") }
  end

  test "allows a move without liberties when it captures" do
    b = board(<<~B).play(:white, "A1")
      O . .
      X O .
      . X .
    B

    assert_equal :white, b.at("A1")
    assert b.empty?("A2")
  end

  test "forbids retaking a ko immediately" do
    b = board(KO).play(:black, "C2")

    assert b.empty?("B2")
    assert_raises(Go::IllegalMove, match: /ko/) { b.play(:white, "B2") }
  end

  test "allows retaking a ko after a move elsewhere" do
    b = board(KO).play(:black, "C2").play(:white, "E5").play(:black, "E4").play(:white, "B2")

    assert b.empty?("C2")
  end

  test "allows retaking a ko after passes" do
    b = board(KO).play(:black, "C2").play(:white, "pass").play(:black, "pass")

    assert_nothing_raised { b.play(:white, "B2") }
  end

  test "renders as text with A1 in the bottom left" do
    b = Go::Board.new(3).play(:black, "A1").play(:white, "C3")

    assert_equal ". . O\n. . .\nX . .", b.to_s
  end
end
