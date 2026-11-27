require "test_helper"

class Go::ScoreTest < ActiveSupport::TestCase
  # X = black, O = white, x / o = dead black / white stone. Top row first.
  def score(picture, komi: 0, captures: { black: 0, white: 0 })
    rows = picture.lines.map(&:split)
    stones = {}
    dead = []
    rows.each_with_index do |row, i|
      row.each_with_index do |char, x|
        point = [ x, rows.size - 1 - i ]
        stones[point] = char.casecmp?("x") ? :black : :white unless char == "."
        dead << point if char == "x" || char == "o"
      end
    end
    Go::Score.new(Go::Board.new(rows.size, stones: stones, captures: captures), dead_stones: dead, komi: komi)
  end

  def territory(score, color)
    score.territory[color].map { |p| Go::Coordinate.to_s(p) }.sort
  end

  test "counts territory, prisoners, and komi under Japanese rules" do
    s = score(<<~B, komi: 0.5, captures: { black: 2, white: 1 })
      . X O . .
      . X O . .
      . X O . .
      o X O . .
      . X O . .
    B

    assert_equal %w[A1 A2 A3 A4 A5], territory(s, :black) # including under the dead stone
    assert_equal 10, s.territory[:white].size
    assert_equal 3, s.prisoners(:black)                   # 2 captured + 1 dead
    assert_equal 8, s.total(:black)
    assert_equal 11.5, s.total(:white)                    # 10 + 1 captured + 0.5 komi
    assert_equal "White wins by 3.5", s.result
  end

  # The two inner groups each have one eye (A1, G1) and share one liberty
  # (D1); whoever fills D1 gets captured, so they live in seki. Under
  # Japanese rules eyes in seki aren't territory, even though each is
  # surrounded by one color.
  test "eyes in seki are not territory" do
    s = score(<<~B)
      . O . O X . X
      O O O O X X X
      O . O O X . X
      O O O O X X X
      O O O O X X X
      X X X X O O O
      . X X . O O .
    B

    assert_equal %w[F5 F7], territory(s, :black)
    assert_equal %w[A7 B5 C7], territory(s, :white)
    assert_equal "White wins by 1", s.result
  end

  # F6 looks like black's eye, but white could play there and capture F5, so
  # black must fill it eventually: it isn't territory.
  test "false eyes are not territory" do
    s = score(<<~B)
      . X . X X .
      X . X X O X
      X X X O O O
      O O X O O .
      O . O O O O
      . O O . O O
    B

    assert_equal %w[A6 B5 C6], territory(s, :black)
    assert_equal %w[A1 B2 D1 F3], territory(s, :white)
  end

  test "an equal count is a draw, and points both sides reach are neutral" do
    s = score(<<~B)
      . X . O .
      . X . O .
      . X . O .
      . X . O .
      . X . O .
    B

    assert_empty territory(s, :black) & %w[C1 C2 C3 C4 C5]
    assert_equal "Draw", s.result
  end

  test "summarizes itself for storage" do
    summary = score(<<~B, komi: 0.5).to_h
      . X O . .
      . X O . .
      . X O . .
      o X O . .
      . X O . .
    B

    assert_equal [ "A2" ], summary[:dead_stones]
    assert_equal %w[A1 A2 A3 A4 A5], summary[:territory][:black]
    assert_equal({ territory: 10, prisoners: 0, total: 10.5 }, summary[:white])
  end
end
