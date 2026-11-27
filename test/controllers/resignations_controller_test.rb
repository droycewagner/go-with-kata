require "test_helper"

class ResignationsControllerTest < ActionDispatch::IntegrationTest
  setup { @game = Game.create!(white_player: "katago") }

  test "resigns for the human's color" do
    post game_resignation_path(@game)

    assert_redirected_to game_path(@game)
    assert_equal [ "finished", "black" ], [ @game.reload.status, @game.resigned_by ]
  end

  test "can't resign while KataGo is thinking" do
    @game.request_move!("katago")
    post game_resignation_path(@game)
    follow_redirect!

    assert_select ".alert", /Can't resign: KataGo is still thinking/
    assert @game.reload.playing?
  end
end
