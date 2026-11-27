require "test_helper"

class GamesControllerTest < ActionDispatch::IntegrationTest
  test "index lists games, most recently played first" do
    played_long_ago = Game.create!(last_played_at: 2.days.ago)
    played_recently = Game.create!(last_played_at: 1.hour.ago)
    never_played = Game.create!(created_at: 1.day.ago)
    get root_path

    assert_response :success
    assert_equal [ played_recently, never_played, played_long_ago ].map { |g| game_path(g) },
      css_select(".games tbody a.row-link").map { |a| a["href"] }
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
    assert_select ".status .stone--black[title=?]", "Black to play"
    assert_select ".scoreboard .player--to-play", /Black/
    assert_select ".scoreboard .player", /White.*Komi 6.5/m
    assert_equal [ "KataGo's move", "Ask KataGo", "Ask Claude" ], css_select(".actions button").map { |b| b.text.strip }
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

    assert_select ".status__line", 0 # the board marks the last move
    assert_select ".chat .message--katago .message__meta", /KataGo · move 1\s+E5/
    assert_select ".chat .message--katago .message__body", text: "Black's win rate: 55%."
  end

  test "the banner offers a new game on every page" do
    game = Game.create!

    [ root_path, game_path(game) ].each do |path|
      get path
      assert_select "header.topbar form[action=?] button", games_path, text: "New game"
    end
  end

  test "while a computer thinks, the page schedules a refresh for when the turn times out" do
    game = Game.create!
    freeze_time do
      game.update!(thinking_since: 10.seconds.ago, thinking_player: "katago")
      get game_path(game)
    end

    timeout = KataGo::MovePicker.max_duration.to_i
    assert_select "[data-controller=refresh][data-refresh-after-value=?]", (timeout - 10 + 1).to_s
  end

  test "no refresh is scheduled when nothing is pending" do
    get game_path(Game.create!)

    assert_select "[data-controller=refresh]", 0
  end
end
