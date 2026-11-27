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
end
