require "test_helper"

class ScoreGameJobTest < ActiveJob::TestCase
  setup { @game = Game.create!(status: :scoring) }

  test "records the score" do
    with_fake_katago("score") { ScoreGameJob.perform_now(@game) }

    assert @game.reload.finished?
    assert_equal "White wins by 6.5", @game.result # empty board: komi only
  end

  test "finishes the game without a score when KataGo fails" do
    with_fake_katago("crash") { ScoreGameJob.perform_now(@game) }
    @game.reload

    assert @game.finished?
    assert @game.scoreable?
    assert_match(/KataGo couldn't count the score: .*could not load model/, @game.move_error)
  end
end
