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

    assert_select ".scoreboard__result", /Game over · \+0.5/ do
      assert_select ".stone--white[title=?]", "White wins"
    end
    assert_select ".player--highlight", 1 do
      assert_select ".stone--white"
      assert_select ".player__total", text: "6.5"
      assert_select ".muted", text: /Territory 0 · Prisoners 0 · Komi 6.5/
    end
    assert_select ".player:not(.player--highlight)" do
      assert_select ".player__total", text: "6"
      assert_select ".muted", text: /Territory 5 · Prisoners 1/
    end
    assert_select "button.point[title=A9] .stone--dead"
    assert_select ".territory--white", 2
    assert_select "form[action=?]", game_score_path(game), 0
  end
end
