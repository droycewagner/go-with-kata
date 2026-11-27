require "test_helper"

class KataGo::MovePickerTest < ActiveSupport::TestCase
  setup { @game = Game.create! }

  test "plays KataGo's top choice with its evaluation" do
    move = with_fake_katago("best") { KataGo::MovePicker.new(@game).play! }

    assert_equal [ "E5", "black", "katago" ], [ move.coordinate, move.color, move.player ]
    assert_equal "Black's win rate: 62%. White leads by 1.3 points.", move.comment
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

    assert_equal "Black's win rate: 62%. The score is even.", move.comment
  ensure
    ENV.delete("FAKE_KATAGO_LEAD")
  end
end
