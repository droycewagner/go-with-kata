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

  test "summarizes results for the games list, after the winner's stone" do
    score = ->(black, white) { { "black" => { "total" => black }, "white" => { "total" => white } } }

    assert_equal({ text: "+1.5", winner: "black" }, short_result(Game.new(status: :finished, score: score.(34.0, 32.5))))
    assert_equal({ text: "+8", winner: "white" }, short_result(Game.new(status: :finished, score: score.(20.0, 28.0))))
    assert_equal({ text: "Draw", winner: nil }, short_result(Game.new(status: :finished, score: score.(30.0, 30.0))))
    assert_equal "playing", short_result(Game.new)[:text]
    assert_equal "unscored", short_result(Game.new(status: :finished))[:text]
  end
end
