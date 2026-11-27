require "test_helper"

class AdviceControllerTest < ActionDispatch::IntegrationTest
  setup { @game = Game.create! }

  test "asks Claude and shows it thinking" do
    assert_enqueued_with(job: ClaudeAdviceJob, args: [ @game ]) { post game_advice_path(@game) }
    follow_redirect!

    assert_select ".actions .thinking[aria-label=?]", "Claude is thinking…"
  end

  test "explains why Claude can't be asked" do
    @game.request_move!("katago")
    post game_advice_path(@game)
    follow_redirect!

    assert_select ".alert", /Can't ask Claude: KataGo is already thinking/
  end

  test "shows Claude's answers in the chat, marking the move they follow" do
    @game.play!("E5")
    @game.messages.create!(role: "claude", body: "Take the center.", move_number: 1)
    get game_path(@game)

    assert_select ".chat .message--claude .message__meta", /Claude · after move 1/
    assert_select ".chat .message--claude .message__meta .stone--black"
    assert_select ".chat .message--claude .message__body", text: "Take the center."
  end
end
