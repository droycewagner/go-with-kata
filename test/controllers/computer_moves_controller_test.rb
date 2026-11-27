require "test_helper"

class ComputerMovesControllerTest < ActionDispatch::IntegrationTest
  setup { @game = Game.create! }

  test "starts the computer's turn and shows it thinking" do
    assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ]) do
      post game_computer_moves_path(@game), params: { player: "katago" }
    end
    follow_redirect!

    assert_select ".actions .thinking[aria-hidden=true][title=?]", "KataGo is thinking…"
    assert_select "[role=status]", text: "KataGo is thinking…"
    assert_select "button.point:not([disabled])", 0
  end

  test "explains why a computer player can't move" do
    @game.request_move!("claude")
    post game_computer_moves_path(@game), params: { player: "katago" }
    follow_redirect!

    assert_select ".alert", /KataGo can't move: Claude is already thinking/
  end

  test "rejects an unknown player" do
    post game_computer_moves_path(@game), params: { player: "gnugo" }

    assert_response :bad_request
  end
end
