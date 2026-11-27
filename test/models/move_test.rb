require "test_helper"

class MoveTest < ActiveSupport::TestCase
  test "standing restates KataGo's evaluation for whoever leads" do
    assert_equal({ color: "black", lead: 2.5, win_rate: 0.7 },
      Move.new(evaluation: { "win_rate" => 0.7, "score_lead" => 2.5 }).standing)
    assert_equal({ color: "white", lead: 0.5, win_rate: 0.6 },
      Move.new(evaluation: { "win_rate" => 0.4, "score_lead" => -0.5 }).standing)
    assert_nil Move.new.standing
  end
end
