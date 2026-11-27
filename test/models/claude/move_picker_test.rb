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

  setup { @game = Game.create! }

  test "plays Claude's move with its comment" do
    cli = FakeCli.new({ "move" => "e5", "comment" => "  Taking   the center. " })
    move = Claude::MovePicker.new(@game, cli: cli).play!

    assert_equal [ "E5", "black", "claude", "Taking the center." ],
      [ move.coordinate, move.color, move.player, move.comment ]
  end

  test "describes the position and whose turn it is" do
    @game.play!("E5")
    prompt = Claude::MovePicker.new(@game).prompt

    assert_includes prompt, "Japanese rules (territory scoring), komi 6.5"
    assert_includes prompt, "Moves so far: 1. black E5"
    assert_includes prompt, "   A B C D E F G H J"
    assert_includes prompt, " 5 . . . . X . . . ."
    assert_includes prompt, "You are playing white."
  end

  test "retries an illegal move, explaining why it was rejected" do
    @game.play!("E5")
    cli = FakeCli.new({ "move" => "E5", "comment" => "" }, { "move" => "C3", "comment" => "" })
    move = Claude::MovePicker.new(@game, cli: cli).play!

    assert_equal "C3", move.coordinate
    assert_match(/"E5": E5 is occupied/, cli.prompts.last)
  end

  test "gives up after three illegal moves without playing" do
    cli = FakeCli.new(*Array.new(3) { { "move" => "Z99", "comment" => "" } })

    assert_raises(Claude::MovePicker::NoLegalMove) { Claude::MovePicker.new(@game, cli: cli).play! }
    assert_equal 3, cli.prompts.size
    assert_empty @game.moves
  end

  test "truncates long comments" do
    cli = FakeCli.new({ "move" => "pass", "comment" => "x" * 2000 })
    move = Claude::MovePicker.new(@game, cli: cli).play!

    assert_equal Claude::MovePicker::MAX_COMMENT_LENGTH, move.comment.length
  end

  test "doesn't retry when the game itself refuses the move" do
    cli = FakeCli.new({ "move" => "E5", "comment" => "" })
    @game.define_singleton_method(:play!) { |*, **| raise Go::IllegalMove, "the game is over" }

    assert_raises(Go::IllegalMove, match: /over/) { Claude::MovePicker.new(@game, cli: cli).play! }
    assert_equal 1, cli.prompts.size
  end
end
