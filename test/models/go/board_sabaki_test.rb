require "test_helper"

# Rule cases adapted from the test suite of Sabaki's go-board
# (https://github.com/SabakiHQ/go-board, tests/GoBoard.test.js; MIT License,
# Copyright (c) 2019 Yichuan Shen). Positions keep Sabaki's [x, y]
# coordinates, with y counted from the top of a 19x19 board. Sabaki allows
# suicide and overwriting stones unless asked not to; our rules forbid both,
# so those cases expect Go::IllegalMove.
class Go::BoardSabakiTest < ActiveSupport::TestCase
  def board(black: [], white: [])
    stones = black.to_h { |p| [ point(p), :black ] }.merge(white.to_h { |p| [ point(p), :white ] })
    Go::Board.new(19, stones: stones)
  end

  def point((x, y)) = [ x, 18 - y ]

  def play(board, color, sabaki_point) = board.play(color, point(sabaki_point))

  test "removes captured stones and counts them" do
    black = [ [ 0, 1 ], [ 1, 0 ], [ 1, 2 ], [ 2, 0 ], [ 2, 2 ] ]
    white = [ [ 1, 1 ], [ 2, 1 ] ]
    after = play(board(black: black, white: white), :black, [ 3, 1 ])

    assert_equal :black, after.at(point([ 3, 1 ]))
    black.each { |p| assert_equal :black, after.at(point(p)) }
    white.each { |p| assert after.empty?(point(p)) }
    assert_equal({ black: 2, white: 0 }, after.captures)
  end

  test "captures on the edge" do
    after = play(board(black: [ [ 0, 1 ] ], white: [ [ 0, 0 ] ]), :black, [ 1, 0 ])

    assert after.empty?(point([ 0, 0 ]))
    assert_equal :black, after.at(point([ 1, 0 ]))
    assert_equal :black, after.at(point([ 0, 1 ]))
    assert_equal({ black: 1, white: 0 }, after.captures)
  end

  test "rejects multi-stone suicide" do
    before = board(black: [ [ 0, 1 ], [ 1, 0 ], [ 1, 2 ], [ 2, 0 ], [ 2, 2 ], [ 3, 1 ] ], white: [ [ 1, 1 ] ])

    assert_raises(Go::IllegalMove, match: /suicide/) { play(before, :white, [ 2, 1 ]) }
  end

  test "rejects playing on a stone" do
    before = board(black: [ [ 10, 9 ], [ 10, 10 ], [ 10, 11 ] ], white: [ [ 10, 8 ], [ 9, 9 ], [ 11, 9 ] ])

    assert_raises(Go::IllegalMove, match: /occupied/) { play(before, :white, [ 10, 10 ]) }
  end

  test "a pass leaves the board unchanged" do
    before = board(white: [ [ 1, 1 ] ])

    assert_equal before.to_s, before.pass.to_s
  end

  test "rejects an immediate ko recapture" do
    before = board(black: [ [ 0, 1 ], [ 1, 0 ], [ 1, 2 ], [ 2, 1 ] ], white: [ [ 2, 0 ], [ 2, 2 ], [ 3, 1 ] ])
    after = play(before, :white, [ 1, 1 ]) # captures [2, 1]

    assert after.empty?(point([ 2, 1 ]))
    assert_raises(Go::IllegalMove, match: /ko/) { play(after, :black, [ 2, 1 ]) }
  end
end
