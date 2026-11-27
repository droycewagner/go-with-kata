require "test_helper"

class ComputerMoveJobTest < ActiveJob::TestCase
  setup { @game = Game.create! }

  test "plays the computer's move and ends its turn" do
    @game.request_move!("katago")
    with_fake_katago("best") { ComputerMoveJob.perform_now(@game, "katago") }
    @game.reload

    assert_equal [ "E5", "katago" ], [ @game.last_move.coordinate, @game.last_move.player ]
    assert_not @game.thinking?
    assert_nil @game.move_error
  end

  test "records an engine error and ends its turn" do
    @game.request_move!("claude")
    with_fake_katago("best") { with_fake_claude("error") { ComputerMoveJob.perform_now(@game, "claude") } }
    @game.reload

    assert_empty @game.moves
    assert_not @game.thinking?
    assert_equal "Claude couldn't move: API Error: 529 Overloaded", @game.move_error
  end

  test "ends its turn and re-raises on an unexpected error" do
    @game.request_move!("claude")
    with_fake_katago("best") do
      with_fake_claude("move") do
        Rails.configuration.x.claude.max_calls_per_hour = "not a number"
        assert_raises(ArgumentError) { ComputerMoveJob.perform_now(@game, "claude") }
      end
    end

    assert_not @game.reload.thinking?
    assert_match(/something went wrong/, @game.move_error)
  end
end
