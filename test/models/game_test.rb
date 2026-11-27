require "test_helper"

class GameTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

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

  test "requesting a Claude move locks the game and queues the job" do
    assert_enqueued_with(job: ClaudeMoveJob, args: [ @game ]) { @game.request_claude_move! }

    assert @game.claude_thinking?
    assert_raises(Go::IllegalMove, match: /already thinking/) { @game.request_claude_move! }
    assert_raises(Go::IllegalMove, match: /still thinking/) { @game.play!("E5") }
  end

  test "a Claude turn that never finished expires" do
    @game.update!(claude_requested_at: (Claude::MovePicker.max_duration + 1.minute).ago)

    assert_not @game.claude_thinking?
    assert_nothing_raised { @game.request_claude_move! }
  end

  test "Claude can't move in a finished game or past the rate limit" do
    with_fake_claude("move", max_calls_per_hour: 0) do
      assert_raises(Claude::RateLimited) { @game.request_claude_move! }
    end

    @game.update!(status: :finished)
    assert_raises(Go::IllegalMove, match: /over/) { @game.request_claude_move! }
  end

  test "a move clears Claude's last error" do
    @game.update!(claude_error: "API Error: 529 Overloaded")
    @game.play!("E5")

    assert_nil @game.reload.claude_error
  end

  test "accepts pass with stray whitespace" do
    assert @game.play!(" pass ").pass?
  end
end
