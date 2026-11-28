require "test_helper"

class Claude::ChatTest < ActiveSupport::TestCase
  class FakeEngine
    def analyze(_game, **)
      { "moveInfos" => [ { "order" => 0, "move" => "C3", "winrate" => 0.4, "scoreLead" => -1.0, "visits" => 50, "pv" => %w[C3 G7] } ] }
    end
  end

  # Streams its pieces like Claude::Cli#stream, then fails if given an error.
  class FakeCli
    attr_reader :prompts, :options

    def initialize(*pieces, error: nil)
      @pieces = pieces
      @error = error
      @prompts = []
      @options = []
    end

    def stream(prompt, **options)
      @prompts << prompt
      @options << options
      so_far = +""
      @pieces.each { |piece| yield so_far << piece }
      raise @error if @error

      so_far
    end
  end

  setup do
    @game = Game.create!(white_player: "katago")
    @game.play!("E5", player: "human")
    @game.play!("C3", player: "katago")
    @message = @game.messages.create!(role: "user", body: "Should I worry about C3?", move_number: 2)
  end

  def chat(cli) = Claude::Chat.new(@game, cli: cli, engine: FakeEngine.new)

  test "replies to the player's message in the chat, with KataGo's moves to show as buttons" do
    cli = FakeCli.new("  ", "Approach it ", "from C5.  ")
    reply = chat(cli).reply_to!(@message)

    assert_equal [ "claude", "Approach it from C5.", 2 ], [ reply.role, reply.reload.body, reply.move_number ]
    assert_equal({ "kind" => "chat", "reply_to" => @message.id, "color" => "black", "katago_moves" => [ "C3" ] }, reply.data)
    assert_not reply.advice?
    assert_equal [ { purpose: "chat", game: @game, system_prompt: Claude::Chat::CHAT_PROMPT } ], cli.options
    assert_equal 1, @game.messages.where(role: "claude").count
  end

  test "the reply is in the chat while Claude is still writing it" do
    bodies = []
    cli = FakeCli.new("Approach it ", "from C5.")
    cli.define_singleton_method(:stream) do |prompt, **options, &block|
      super(prompt, **options) { |so_far| block.call(so_far).tap { bodies << Message.where(role: "claude").pluck(:body) } }
    end
    chat(cli).reply_to!(@message)

    assert_equal [ [ "Approach it" ], [ "Approach it from C5." ] ], bodies
  end

  test "a reply that fails partway is taken out of the chat" do
    cli = FakeCli.new("Approach it ", "from", error: Claude::Failed.new("API Error: 500"))

    assert_raises(Claude::Failed) { chat(cli).reply_to!(@message) }
    assert_empty @game.messages.where(role: "claude")
  end

  test "a reply whose text only arrives at the end is still posted" do
    cli = FakeCli.new
    cli.define_singleton_method(:stream) { |*, **| " Approach. " }
    reply = chat(cli).reply_to!(@message)

    assert_equal [ "Approach.", true ], [ reply.body, reply.persisted? ]
  end

  test "an empty reply fails with a reason" do
    assert_raises(Claude::Failed, match: /empty/) { chat(FakeCli.new("  ")).reply_to!(@message) }
    assert_empty @game.messages.where(role: "claude")
  end

  test "the prompt has the conversation, the position, and the player's message" do
    @game.messages.create!(role: "claude", body: "Black is solid.", move_number: 1, data: { "kind" => "advice" })
    @game.messages.create!(role: "katago", body: "Top moves", move_number: 1, data: { "candidates" => [] })
    message = @game.messages.create!(role: "user", body: "And now?", move_number: 2)
    cli = FakeCli.new("Approach.")
    chat(cli).reply_to!(message)

    prompt = cli.prompts.first
    assert_includes prompt, "The chat so far, oldest first:\n" \
      "[after move 2] Player: Should I worry about C3?\n[after move 1] You (Claude): Black is solid.\n\n"
    assert_not_includes prompt, "Top moves"
    assert_includes prompt, "Moves so far: 1. black E5, 2. white C3"
    assert_includes prompt, "It's black's turn. The player is black. The player writes:\nAnd now?\n"
    assert_equal 1, prompt.scan("And now?").size # not repeated in the history
  end

  test "doesn't ask Claude twice for one message" do
    first = chat(FakeCli.new("Approach.")).reply_to!(@message)
    cli = FakeCli.new("Something else.")

    assert_equal first, chat(cli).reply_to!(@message)
    assert_empty cli.prompts
  end

  test "Ask Claude posts its read on the position, with KataGo's candidates in the prompt" do
    cli = FakeCli.new("Approach ", "from C3.")
    answer = chat(cli).advise!

    assert_equal [ "claude", "Approach from C3.", 2 ], [ answer.role, answer.body, answer.move_number ]
    assert_equal({ "kind" => "advice", "color" => "black", "katago_moves" => [ "C3" ] }, answer.data)
    assert answer.advice?
    assert_equal [ { purpose: "advice", game: @game, system_prompt: Claude::Chat::ADVICE_PROMPT } ], cli.options

    prompt = cli.prompts.first
    assert_includes prompt, "Its top candidates for black"
    assert_includes prompt, "1. C3: win rate 40%, trails by 1 point"
    assert_includes prompt, "[after move 2] Player: Should I worry about C3?" # the chat so far
    assert_includes prompt, "It's black's turn. The player to move asks for your read on the position."
    assert_equal 2, @game.moves.count
  end

  test "Ask Claude doesn't ask again for a position it already answered" do
    first = chat(FakeCli.new("Approach.")).advise!
    cli = FakeCli.new("Something else.")

    assert_equal first, chat(cli).advise!
    assert_empty cli.prompts
  end
end
