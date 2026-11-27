require "test_helper"

class ScoresControllerTest < ActionDispatch::IntegrationTest
  test "starts counting a finished game" do
    game = Game.create!(status: :finished, result: "Both players passed")

    assert_enqueued_with(job: ScoreGameJob) { post game_score_path(game) }
    assert game.reload.scoring?
  end

  test "shows the score and marks territory and dead stones" do
    game = Game.create!
    game.play!("A9")
    game.update!(status: :finished, result: "White wins by 0.5", score: {
      result: "White wins by 0.5", komi: 6.5,
      black: { territory: 5, prisoners: 1, total: 6.0 },
      white: { territory: 0, prisoners: 0, total: 6.5 },
      dead_stones: [ "A9" ], territory: { black: [], white: %w[A9 B9] }
    })
    get game_path(game)

    assert_select ".status", /Game over: White wins by 0.5/
    assert_select ".score__total td", text: "6.5"
    assert_select "button.point[title=A9] .stone--dead"
    assert_select ".territory--white", 2
    assert_select "form[action=?]", game_score_path(game), 0
  end
end
