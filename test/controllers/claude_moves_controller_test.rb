require "test_helper"

class ClaudeMovesControllerTest < ActionDispatch::IntegrationTest
  setup { @game = Game.create! }

  test "starts Claude's turn and shows it thinking" do
    assert_enqueued_jobs 1, only: ClaudeMoveJob do
      post game_claude_move_path(@game)
    end
    follow_redirect!

    assert_select ".thinking", /Claude is thinking/
    assert_select "button.point:not([disabled])", 0
  end

  test "explains why Claude can't move" do
    @game.request_claude_move!
    post game_claude_move_path(@game)
    follow_redirect!

    assert_select ".alert", /already thinking/
  end
end
