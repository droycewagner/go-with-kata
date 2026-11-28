require "test_helper"

class Claude::ChatTest < ActiveSupport::TestCase
  FakeCli = Claude::AdvisorTest::FakeCli
  FakeEngine = Claude::AdvisorTest::FakeEngine

  setup do
    @game = Game.create!(white_player: "katago")
    @game.play!("E5", player: "human")
    @game.play!("C3", player: "katago")
    @message = @game.messages.create!(role: "user", body: "Should I worry about C3?", move_number: 2)
  end

  test "replies to the player's message in the chat, with KataGo's moves to show as buttons" do
    cli = FakeCli.new({ "reply" => "  Approach it from C5.  " })
    reply = Claude::Chat.new(@game, cli: cli, engine: FakeEngine.new).reply_to!(@message)

    assert_equal [ "claude", "Approach it from C5.", 2 ], [ reply.role, reply.body, reply.move_number ]
    assert_equal({ "kind" => "chat", "reply_to" => @message.id, "color" => "black", "katago_moves" => [ "C3" ] }, reply.data)
    assert_not reply.advice?
    assert_equal [ "chat" ], cli.purposes
  end

  test "the prompt has the conversation, the position, and the player's message" do
    @game.messages.create!(role: "claude", body: "Black is solid.", move_number: 1, data: { "kind" => "advice" })
    @game.messages.create!(role: "katago", body: "Top moves", move_number: 1, data: { "candidates" => [] })
    message = @game.messages.create!(role: "user", body: "And now?", move_number: 2)
    cli = FakeCli.new({ "reply" => "Approach." })
    Claude::Chat.new(@game, cli: cli, engine: FakeEngine.new).reply_to!(message)

    prompt = cli.prompts.first
    assert_includes prompt, "The chat so far, oldest first:\n" \
      "[after move 2] Player: Should I worry about C3?\n[after move 1] You (Claude): Black is solid.\n\n"
    assert_not_includes prompt, "Top moves"
    assert_includes prompt, "Moves so far: 1. black E5, 2. white C3"
    assert_includes prompt, "It's black's turn. The player is black. The player writes:\nAnd now?\n"
    assert_equal 1, prompt.scan("And now?").size # not repeated in the history
  end

  test "doesn't ask Claude twice for one message" do
    first = Claude::Chat.new(@game, cli: FakeCli.new({ "reply" => "Approach." }), engine: FakeEngine.new).reply_to!(@message)
    cli = FakeCli.new({ "reply" => "Something else." })

    assert_equal first, Claude::Chat.new(@game, cli: cli, engine: FakeEngine.new).reply_to!(@message)
    assert_empty cli.prompts
  end
end
