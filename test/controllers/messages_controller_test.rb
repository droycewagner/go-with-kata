require "test_helper"

class MessagesControllerTest < ActionDispatch::IntegrationTest
  setup { @game = Game.create! }

  test "posts the player's message and has Claude reply" do
    assert_enqueued_jobs(1, only: ClaudeReplyJob) do
      post game_messages_path(@game), params: { message: { body: "What now?" } }
    end
    follow_redirect!

    assert_select ".chat .message--user .message__meta.visually-hidden", /You/
    assert_select ".chat .message--user .message__body", text: "What now?"
    assert_select ".chat__form button[type=submit][aria-label=Send][disabled]"
    assert_select "[role=status]", text: "Claude is thinking…"
  end

  test "explains why a message can't be sent" do
    post game_messages_path(@game), params: { message: { body: "  " } }
    follow_redirect!

    assert_select ".alert", /Can't send that: body can't be blank/
    assert_not @game.reload.thinking?
  end

  test "offers the form only while the game is being played" do
    get game_path(@game)
    assert_select ".chat__form[action=?] textarea#chat-message[data-turbo-permanent]", game_messages_path(@game)

    @game.update!(status: :finished)
    get game_path(@game)
    assert_select ".chat__form", count: 0
  end
end
