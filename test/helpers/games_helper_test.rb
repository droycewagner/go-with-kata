require "test_helper"

class GamesHelperTest < ActionView::TestCase
  test "marks the edges the point sits on" do
    assert_equal "point edge-left edge-bottom", point_classes(0, 0, 9)
    assert_equal "point edge-right edge-top", point_classes(8, 8, 9)
    assert_equal "point", point_classes(1, 1, 9)
  end

  test "marks star points" do
    assert_equal "point star", point_classes(4, 4, 9)
    assert_equal "point star", point_classes(15, 3, 19)
  end
end
