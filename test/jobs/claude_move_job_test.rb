require "test_helper"

class ClaudeMoveJobTest < ActiveJob::TestCase
  setup do
    @game = Game.create!
    @game.request_claude_move!
  end

  test "plays Claude's move and ends its turn" do
    with_fake_claude("move") { ClaudeMoveJob.perform_now(@game) }
    @game.reload

    assert_equal "E5", @game.last_move.coordinate
    assert_not @game.claude_thinking?
    assert_nil @game.claude_error
  end

  test "records a Claude error and ends its turn" do
    with_fake_claude("error") { ClaudeMoveJob.perform_now(@game) }
    @game.reload

    assert_empty @game.moves
    assert_not @game.claude_thinking?
    assert_equal "API Error: 529 Overloaded", @game.claude_error
  end

  test "ends its turn and re-raises on an unexpected error" do
    with_fake_claude("move") do
      Rails.configuration.x.claude.max_calls_per_hour = "not a number"
      assert_raises(ArgumentError) { ClaudeMoveJob.perform_now(@game) }
    end

    assert_not @game.reload.claude_thinking?
    assert_match(/something went wrong/, @game.claude_error)
  end
end
