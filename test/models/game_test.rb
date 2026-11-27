require "test_helper"

class GameTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup { @game = Game.create! }

  test "defaults to a 9x9 game in progress with black to play" do
    assert_equal 9, @game.board_size
    assert_equal 6.5, @game.komi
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

  test "two passes in a row end the game and start scoring" do
    @game.play!("E5")
    @game.play!("pass")
    assert @game.playing?

    assert_enqueued_with(job: ScoreGameJob, args: [ @game ]) { @game.play!("PASS") }
    assert @game.scoring?
    assert_raises(Go::IllegalMove, match: /over/) { @game.play!("C3") }
  end

  test "a finished game without a score can be counted again" do
    @game.update!(status: :finished, result: "Both players passed")

    assert @game.scoreable?
    assert_enqueued_with(job: ScoreGameJob) { @game.request_score! }
    assert @game.scoring?
    assert_raises(Go::IllegalMove, match: /already/) { @game.request_score! }
  end

  test "a game stuck in scoring can be counted again" do
    @game.update!(status: :scoring)
    assert_not @game.scoreable?

    @game.update_columns(updated_at: 2.minutes.ago)
    assert @game.scoreable?
  end

  test "a game in progress can't be counted" do
    assert_raises(Go::IllegalMove, match: /isn't over/) { @game.request_score! }
  end

  test "requesting a computer move locks the game and queues the job" do
    assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ]) { @game.request_move!("katago") }

    assert @game.thinking?
    assert_equal "KataGo", @game.thinking_player_name
    assert_raises(Go::IllegalMove, match: /KataGo is already thinking/) { @game.request_move!("claude") }
    assert_raises(Go::IllegalMove, match: /KataGo is still thinking/) { @game.play!("E5") }
    assert_nothing_raised { @game.play!("E5", player: "katago") }
  end

  test "a turn that never finished expires" do
    @game.update!(thinking_player: "claude", thinking_since: (Claude::MovePicker.max_duration + 1.minute).ago)

    assert_not @game.thinking?
    assert_nothing_raised { @game.request_move!("katago") }
  end

  test "finishing a turn unlocks the game and keeps any error" do
    @game.request_move!("claude")
    @game.finish_turn!(error: "API Error: 529 Overloaded")

    assert_not @game.thinking?
    assert_equal "Claude couldn't move: API Error: 529 Overloaded", @game.move_error
  end

  test "computer players can't move in a finished game, and Claude respects its rate limit" do
    with_fake_claude("move", max_calls_per_hour: 0) do
      assert_raises(Claude::RateLimited) { @game.request_move!("claude") }
      assert_nothing_raised { @game.request_move!("katago") }
    end

    @game.update!(status: :finished)
    assert_raises(Go::IllegalMove, match: /over/) { @game.request_move!("katago") }
  end

  test "rejects unknown computer players" do
    assert_raises(ArgumentError) { @game.request_move!("gnugo") }
  end

  test "a move clears the last error" do
    @game.update!(move_error: "KataGo couldn't move: timeout")
    @game.play!("E5")

    assert_nil @game.reload.move_error
  end

  test "accepts pass with stray whitespace" do
    assert @game.play!(" pass ").pass?
  end

  test "komi must be a multiple of 0.5" do
    assert Game.new(komi: 7.5).valid?
    assert_not Game.new(komi: 6.3).valid?
  end

  test "a move that loses a race with another move is rejected cleanly" do
    @game.moves.load
    Move.create!(game: @game, number: 1, color: "black", coordinate: "C3")

    assert_raises(Go::IllegalMove, match: /just played/) { @game.play!("E5") }
  end

  test "an unrecognized thinking player doesn't count as thinking" do
    @game.update_columns(thinking_since: Time.current, thinking_player: "gnugo")

    assert_not @game.thinking?
  end

  test "records when the game was last played" do
    travel_to Time.zone.local(2026, 11, 27, 14, 0) do
      @game.play!("E5")
    end

    assert_equal Time.zone.local(2026, 11, 27, 14, 0), @game.reload.last_played_at
  end

  test "asking Claude locks the game and queues the advice job" do
    assert_enqueued_with(job: ClaudeAdviceJob, args: [ @game ]) { @game.request_advice! }

    assert @game.thinking?
    assert_equal "Claude", @game.thinking_player_name
    assert_raises(Go::IllegalMove, match: /Claude is already thinking/) { @game.request_move!("katago") }
  end

  test "Claude can't be asked in a finished game or past the rate limit" do
    with_fake_claude("move", max_calls_per_hour: 0) do
      assert_raises(Claude::RateLimited) { @game.request_advice! }
    end

    @game.update!(status: :finished)
    assert_raises(Go::IllegalMove, match: /over/) { @game.request_advice! }
  end

  test "the chat interleaves move comments and Claude's answers in game order" do
    @game.play!("E5", player: "katago", comment: "Even game.")
    @game.play!("C3", player: "katago", comment: "Still even.")
    # Created last, but about the position after move 1.
    @game.messages.create!(role: "claude", body: "Approach.", move_number: 1)

    entries = @game.reload.chat_entries
    assert_equal [ "Even game.", "Approach.", "Still even." ], entries.map { |e| e.try(:comment) || e.body }
  end
end
