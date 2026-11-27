require "test_helper"

class Claude::AdvisorTest < ActiveSupport::TestCase
  class FakeCli
    attr_reader :prompts, :purposes

    def initialize(reply)
      @reply = reply
      @prompts = []
      @purposes = []
    end

    def call(prompt, purpose:, **)
      @prompts << prompt
      @purposes << purpose
      @reply
    end
  end

  class FakeEngine
    def analyze(_game, **)
      { "moveInfos" => [ { "order" => 0, "move" => "C3", "winrate" => 0.4, "scoreLead" => -1.0, "visits" => 50, "pv" => %w[C3 G7] } ] }
    end
  end

  setup do
    @game = Game.create!
    @game.play!("E5")
  end

  test "posts Claude's read on the position to the chat, without playing" do
    cli = FakeCli.new({ "reply" => "  White should approach from C3.\n\nE5 is strong.  " })
    message = Claude::Advisor.new(@game, cli: cli, engine: FakeEngine.new).answer!

    assert_equal [ "claude", "White should approach from C3.\n\nE5 is strong.", 1 ],
      [ message.role, message.body, message.move_number ]
    assert_equal({ "kind" => "advice", "color" => "white", "katago_moves" => [ "C3" ] }, message.data)
    assert_equal 1, @game.moves.count
    assert_equal [ "advice" ], cli.purposes
  end

  test "asks from the point of view of the player to move, with KataGo's candidates" do
    cli = FakeCli.new({ "reply" => "Approach." })
    Claude::Advisor.new(@game, cli: cli, engine: FakeEngine.new).answer!

    prompt = cli.prompts.first
    assert_includes prompt, "Moves so far: 1. black E5"
    assert_includes prompt, "Its top candidates for white"
    assert_includes prompt, "1. C3: win rate 60%, leads by 1 point"
    assert_includes prompt, "It's white's turn. The player to move asks for your read on the position."
  end

  test "doesn't ask Claude again for a position it already answered" do
    first = Claude::Advisor.new(@game, cli: FakeCli.new({ "reply" => "Approach." }), engine: FakeEngine.new).answer!
    cli = FakeCli.new({ "reply" => "Something else." })

    assert_equal first, Claude::Advisor.new(@game, cli: cli, engine: FakeEngine.new).answer!
    assert_empty cli.prompts
  end
end
