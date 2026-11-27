require "test_helper"

class GamesControllerTest < ActionDispatch::IntegrationTest
  test "index lists games" do
    game = Game.create!
    get root_path

    assert_response :success
    assert_select "a[href=?]", game_path(game)
  end

  test "create starts a new game and shows it" do
    assert_difference -> { Game.count } do
      post games_path
    end
    assert_redirected_to game_path(Game.last)
  end

  test "show renders a 9x9 board of clickable points" do
    game = Game.create!
    get game_path(game)

    assert_response :success
    assert_select ".board button.point", 81
    assert_select "button.point[title=A1]"
    assert_select "button.point[title=J9]"
    assert_select ".status", /Black/
  end

  test "occupied points are disabled and show a stone" do
    game = Game.create!
    game.play!("E5")
    get game_path(game)

    assert_select "button.point[title=E5][disabled] .stone--black.last-move"
  end

  test "shows who made the last move and their comment" do
    game = Game.create!
    game.play!("E5", player: "katago", comment: "Black's win rate: 55%.")
    get game_path(game)

    assert_select ".status p", /last: black E5 \(KataGo\)/
    assert_select ".comment--katago", text: "KataGo: Black's win rate: 55%."
  end
end
