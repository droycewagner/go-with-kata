require "test_helper"

class Go::ScoreTest < ActiveSupport::TestCase
  # Stones: X = black, O = white. Top row first.
  def board(picture, captures: { black: 0, white: 0 })
    rows = picture.lines.map(&:split)
    stones = {}
    rows.each_with_index do |row, i|
      row.each_with_index do |char, x|
        stones[[ x, rows.size - 1 - i ]] = { "X" => :black, "O" => :white }[char] if char != "."
      end
    end
    Go::Board.new(rows.size, stones: stones, captures: captures)
  end

  # Owners: b = black, w = white, . = nobody. Top row first.
  def ownership(picture)
    rows = picture.lines.map(&:split)
    rows.each_with_index.flat_map do |row, i|
      row.each_with_index.map { |char, x| [ [ x, rows.size - 1 - i ], { "b" => 1.0, "w" => -1.0, "." => 0.0 }[char] ] }
    end.to_h
  end

  BOARD = <<~B
    . X O . .
    . X O . .
    . X O . .
    O X O . .
    . X O . .
  B

  OWNERSHIP = <<~O
    b b w w w
    b b w w w
    b b w w w
    b b w w w
    b b w w w
  O

  test "counts territory, prisoners, and komi under Japanese rules" do
    score = Go::Score.new(board(BOARD, captures: { black: 2, white: 1 }), ownership(OWNERSHIP), komi: 0.5)

    assert_equal [ [ 0, 1 ] ], score.dead_stones[:white]
    assert_equal 5, score.territory[:black].size  # A1, A3–A5, and A2 under the dead stone
    assert_equal 10, score.territory[:white].size
    assert_equal 3, score.prisoners(:black)       # 2 captured + 1 dead
    assert_equal 8, score.total(:black)
    assert_equal 11.5, score.total(:white)        # 10 + 1 captured + 0.5 komi
    assert_equal "White wins by 3.5", score.result
  end

  test "neutral points and live stones count for nobody" do
    score = Go::Score.new(board(BOARD), ownership(OWNERSHIP.tr("w", ".")), komi: 0)

    assert_empty score.territory[:white]
    assert_empty score.dead_stones[:black]
    assert_equal "Black wins by 6", score.result
  end

  test "an equal count is a draw" do
    score = Go::Score.new(board(BOARD), ownership(OWNERSHIP), komi: -4)

    assert_equal "Draw", score.result
  end

  test "summarizes itself for storage" do
    summary = Go::Score.new(board(BOARD), ownership(OWNERSHIP), komi: 0.5).to_h

    assert_equal [ "A2" ], summary[:dead_stones]
    assert_equal %w[A1 A2 A3 A4 A5], summary[:territory][:black]
    assert_equal({ territory: 10, prisoners: 0, total: 10.5 }, summary[:white])
  end
end
