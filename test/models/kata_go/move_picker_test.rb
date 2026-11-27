require "test_helper"

class KataGo::MovePickerTest < ActiveSupport::TestCase
  setup { @game = Game.create! }

  test "plays KataGo's top choice with its evaluation" do
    move = with_fake_katago("best") { KataGo::MovePicker.new(@game).play! }

    assert_equal [ "E5", "black", "katago" ], [ move.coordinate, move.color, move.player ]
    assert_equal({ "win_rate" => 0.62, "score_lead" => -1.3 }, move.evaluation)
    assert_nil move.comment
  end

  test "plays a pass" do
    ENV["FAKE_KATAGO_MOVE"] = "pass"
    move = with_fake_katago("best") { KataGo::MovePicker.new(@game).play! }

    assert move.pass?
  ensure
    ENV.delete("FAKE_KATAGO_MOVE")
  end

  test "calls a near-zero lead even" do
    ENV["FAKE_KATAGO_LEAD"] = "-0.04"
    move = with_fake_katago("best") { KataGo::MovePicker.new(@game).play! }

    assert_equal({ color: nil, lead: 0, win_rate: 0.5 }, move.standing)
  ensure
    ENV.delete("FAKE_KATAGO_LEAD")
  end

  test "a human-like player plays the human model's move for its rank" do
    move = with_fake_katago("best", human_model: "fake-human.bin.gz") do
      KataGo::MovePicker.new(@game, player: "katago_10k").play!.tap do |played|
        @answer = KataGo::Engine.new.analyze(@game, human_profile: "rank_10k")
        played
      end
    end

    assert_equal [ "G7", "katago_10k" ], [ move.coordinate, move.player ]
    assert_nil move.evaluation # KataGo's search didn't include G7
    assert_equal({ "humanSLProfile" => "rank_10k", "ignorePreRootHistory" => false }, @answer["query"]["overrideSettings"])
    assert @answer["query"]["includePolicy"]
    assert_equal "fake-human.bin.gz", @answer["args"][@answer["args"].index("-human-model") + 1]
  end

  test "a human-like move gets KataGo's evaluation of that move, not of its own choice" do
    ENV["FAKE_KATAGO_HUMAN_MOVE"] = "C3" # the fake's search has C3 at 55%, black -0.4
    move = with_fake_katago("best", human_model: "fake-human.bin.gz") do
      KataGo::MovePicker.new(@game, player: "katago_10k").play!
    end

    assert_equal [ "C3", { "win_rate" => 0.55, "score_lead" => -0.4 } ], [ move.coordinate, move.evaluation ]
  ensure
    ENV.delete("FAKE_KATAGO_HUMAN_MOVE")
  end

    test "a human-like player passes when KataGo would" do
    ENV["FAKE_KATAGO_MOVE"] = "pass"
    move = with_fake_katago("best", human_model: "fake-human.bin.gz") do
      KataGo::MovePicker.new(@game, player: "katago_1d").play!
    end

    assert move.pass?
  ensure
    ENV.delete("FAKE_KATAGO_MOVE")
  end

  # Answers with a fixed analysis, like KataGo's but without running it.
  FakeEngine = Struct.new(:answer) do
    def analyze(*, **) = answer
  end

  test "human-like moves are drawn in proportion to the human model's predictions" do
    # 9x9: A9 is the first point, B9 the second; the last entry is pass.
    # -1 marks illegal points (here C9 and D9), which must never be drawn.
    policy = [ 0.25, 0.75, -1, -1, *Array.new(77, 0.0), 0.5 ]
    engine = FakeEngine.new({ "moveInfos" => [ { "order" => 0, "move" => "E5" } ],
      "rootInfo" => { "winrate" => 0.5, "scoreLead" => 0.0 }, "humanPolicy" => policy })
    pick = ->(roll) { KataGo::MovePicker.new(Game.create!, player: "katago_10k", engine: engine, random: Struct.new(:rand).new(roll)).play!.coordinate }

    assert_equal [ "A9", "B9", "B9" ], [ pick[0.2], pick[0.3], pick[0.99] ] # never pass
  end

  test "a human-like player fails clearly without the human model" do
    engine = FakeEngine.new({ "moveInfos" => [ { "order" => 0, "move" => "E5" } ], "rootInfo" => {} })

    assert_raises(KataGo::Failed, match: /human-like model isn't loaded/) do
      KataGo::MovePicker.new(@game, player: "katago_10k", engine: engine).play!
    end
  end

  test "a human-like player fails clearly when KataGo runs without the human model" do
    assert_raises(KataGo::Failed, match: /human-like model isn't loaded/) do
      with_fake_katago("best") { KataGo::MovePicker.new(@game, player: "katago_10k").play! }
    end
  end
end
