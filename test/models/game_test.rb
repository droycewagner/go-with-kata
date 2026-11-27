require "test_helper"

class GameTest < ActiveSupport::TestCase
  setup { @game = Game.create! }

  test "defaults to a 9x9 game in progress with black to play" do
    assert_equal 9, @game.board_size
    assert_equal 7.0, @game.komi
    assert @game.playing?
    assert_equal "black", @game.next_color
  end

  test "rejects unsupported board sizes" do
    assert_not Game.new(board_size: 10).valid?
  end

  test "players alternate and moves are numbered" do
    @game.play!("E5")
    @game.play!("c3")

    assert_equal [ [ 1, "black", "E5" ], [ 2, "white", "C3" ] ],
      @game.moves.map { |m| [ m.number, m.color, m.coordinate ] }
    assert_equal "black", @game.next_color
  end

  test "rebuilds the board from its moves" do
    @game.play!("E5")
    @game.play!("C3")

    board = @game.reload.board
    assert_equal :black, board.at("E5")
    assert_equal :white, board.at("C3")
  end

  test "rejects an illegal move without recording it" do
    @game.play!("E5")

    assert_raises(Go::IllegalMove) { @game.play!("E5") }
    assert_raises(Go::IllegalMove) { @game.play!("Z9") }
    assert_equal 1, @game.moves.count
  end

  test "two passes in a row end the game" do
    @game.play!("E5")
    @game.play!("pass")
    assert @game.playing?

    @game.play!("PASS")
    assert @game.finished?
    assert_equal "Both players passed", @game.result
    assert_raises(Go::IllegalMove) { @game.play!("C3") }
  end
end
