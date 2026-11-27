require "test_helper"

class Go::HandicapTest < ActiveSupport::TestCase
  def coordinates(size, count) = Go::Handicap.points(size, count).map { |point| Go::Coordinate.to_s(point) }

  test "places stones on the star points in the traditional order" do
    assert_equal %w[Q16 D4], coordinates(19, 2)
    assert_equal %w[Q16 D4 Q4 D16], coordinates(19, 4)
    assert_equal %w[Q16 D4 Q4 D16 K10], coordinates(19, 5)
    assert_equal %w[Q16 D4 Q4 D16 D10 Q10], coordinates(19, 6)
    assert_equal %w[Q16 D4 Q4 D16 D10 Q10 K4 K16 K10], coordinates(19, 9)
  end

  test "uses the 3rd line on 9x9 and the 4th on 13x13" do
    assert_equal %w[G7 C3 G3 C7 E5], coordinates(9, 5)
    assert_equal %w[K10 D4 K4 D10 G7], coordinates(13, 5)
  end

  test "no handicap is no stones; one stone isn't a handicap" do
    assert_empty Go::Handicap.points(9, 0)
    assert_raises(ArgumentError) { Go::Handicap.points(9, 1) }
  end
end
