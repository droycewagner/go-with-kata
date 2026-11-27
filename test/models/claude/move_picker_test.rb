require "test_helper"

class Claude::MovePickerTest < ActiveSupport::TestCase
  # Returns canned replies in order and remembers each prompt.
  class FakeCli
    attr_reader :prompts

    def initialize(*replies)
      @replies = replies
      @prompts = []
    end

    def call(prompt, **)
      @prompts << prompt
      @replies.shift
    end
  end

  # Returns a fixed analysis, from black's point of view like KataGo's.
  class FakeEngine
    ANALYSIS = {
      "moveInfos" => [
        { "order" => 1, "move" => "C3", "winrate" => 0.40, "scoreLead" => -1.0, "visits" => 20, "pv" => %w[C3 G7] },
        { "order" => 0, "move" => "E5", "winrate" => 0.45, "scoreLead" => -0.5, "visits" => 70, "pv" => %w[E5 C3 G7] }
      ]
    }.freeze

    def analyze(_game, **) = ANALYSIS
  end

  class BrokenEngine
    def analyze(_game, **) = raise(KataGo::Failed, "could not load model")
  end

  setup { @game = Game.create! }

  def picker(cli, engine: FakeEngine.new) = Claude::MovePicker.new(@game, cli: cli, engine: engine)

  test "plays Claude's move with its comment" do
    cli = FakeCli.new({ "move" => "e5", "comment" => "  Taking   the center. " })
    move = picker(cli).play!

    assert_equal [ "E5", "black", "claude", "Taking the center." ],
      [ move.coordinate, move.color, move.player, move.comment ]
  end

  test "describes the position and whose turn it is" do
    @game.play!("E5")
    prompt = picker(nil).prompt

    assert_includes prompt, "Japanese rules (territory scoring), komi 6.5"
    assert_includes prompt, "Moves so far: 1. black E5"
    assert_includes prompt, "   A B C D E F G H J"
    assert_includes prompt, " 5 . . . . X . . . ."
    assert_includes prompt, "You are playing white."
  end

  test "retries an illegal move, explaining why it was rejected" do
    @game.play!("E5")
    cli = FakeCli.new({ "move" => "E5", "comment" => "" }, { "move" => "C3", "comment" => "" })
    move = picker(cli).play!

    assert_equal "C3", move.coordinate
    assert_match(/"E5": E5 is occupied/, cli.prompts.last)
  end

  test "gives up after three illegal moves without playing" do
    cli = FakeCli.new(*Array.new(3) { { "move" => "Z99", "comment" => "" } })

    assert_raises(Claude::MovePicker::NoLegalMove) { picker(cli).play! }
    assert_equal 3, cli.prompts.size
    assert_empty @game.moves
  end

  test "truncates long comments" do
    cli = FakeCli.new({ "move" => "pass", "comment" => "x" * 2000 })
    move = picker(cli).play!

    assert_equal Claude::MovePicker::MAX_COMMENT_LENGTH, move.comment.length
  end

  test "doesn't retry when the game itself refuses the move" do
    cli = FakeCli.new({ "move" => "E5", "comment" => "" })
    @game.define_singleton_method(:play!) { |*, **| raise Go::IllegalMove, "the game is over" }

    assert_raises(Go::IllegalMove, match: /over/) { picker(cli).play! }
    assert_equal 1, cli.prompts.size
  end

  test "includes KataGo's candidates from the mover's point of view" do
    @game.play!("C3")
    cli = FakeCli.new({ "move" => "E5", "comment" => "" })
    picker(cli).play!

    prompt = cli.prompts.first
    assert_includes prompt, "Its top candidates for white"
    assert_includes prompt, "1. E5: win rate 55%, leads by 0.5 points; likely continuation E5 C3 G7 (70 visits)"
    assert_includes prompt, "2. C3: win rate 60%, leads by 1.0 points"
  end

  test "plays without KataGo's analysis when KataGo fails" do
    cli = FakeCli.new({ "move" => "E5", "comment" => "" })
    picker(cli, engine: BrokenEngine.new).play!

    assert_not_includes cli.prompts.first, "KataGo"
  end
end
