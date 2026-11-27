require "test_helper"

class Go::CoordinateTest < ActiveSupport::TestCase
  test "parses GTP coordinates with A1 at the bottom left" do
    assert_equal [ 0, 0 ], Go::Coordinate.parse("A1", 9)
    assert_equal [ 2, 2 ], Go::Coordinate.parse("C3", 9)
    assert_equal [ 8, 8 ], Go::Coordinate.parse("J9", 9)
  end

  test "skips the letter I" do
    assert_equal [ 7, 0 ], Go::Coordinate.parse("H1", 9)
    assert_equal [ 8, 0 ], Go::Coordinate.parse("J1", 9)
    assert_raises(Go::IllegalMove) { Go::Coordinate.parse("I1", 9) }
  end

  test "is case and whitespace insensitive" do
    assert_equal [ 4, 4 ], Go::Coordinate.parse(" e5 ", 9)
  end

  test "rejects points off the board and garbage" do
    [ "K1", "A10", "A0", "", "pass", "E", "55" ].each do |bad|
      assert_raises(Go::IllegalMove, bad) { Go::Coordinate.parse(bad, 9) }
    end
  end

  test "formats points" do
    assert_equal "A1", Go::Coordinate.to_s([ 0, 0 ])
    assert_equal "J9", Go::Coordinate.to_s([ 8, 8 ])
  end

  test "round trips on a 19x19 board" do
    assert_equal "T19", Go::Coordinate.to_s(Go::Coordinate.parse("T19", 19))
  end
end
