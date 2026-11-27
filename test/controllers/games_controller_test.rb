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

  test "create starts a game with the chosen settings" do
    assert_difference -> { Game.count } do
      post games_path, params: { game: { board_size: 13, handicap: 3, komi: "", black_player: "human", white_player: "katago" } }
    end
    game = Game.last
    assert_redirected_to game_path(game)
    assert_equal [ 13, 3, 0.5, "human", "katago" ], [ game.board_size, game.handicap, game.komi, game.black_player, game.white_player ]
  end

  test "komi defaults to 6.5 without a handicap, and can be set" do
    post games_path, params: { game: { board_size: 9, handicap: 0, komi: "", black_player: "human", white_player: "human" } }
    assert_equal 6.5, Game.last.komi

    post games_path, params: { game: { board_size: 9, handicap: 0, komi: "7.5", black_player: "human", white_player: "human" } }
    assert_equal 7.5, Game.last.komi
  end

  test "invalid settings show the form again" do
    assert_no_difference -> { Game.count } do
      post games_path, params: { game: { board_size: 9, handicap: 1, komi: "", black_player: "human", white_player: "human" } }
    end
    assert_response :unprocessable_entity
    assert_select ".alert", /Handicap/
  end

  test "the new game form offers the settings, with KataGo as white" do
    get new_game_path

    assert_response :success
    assert_select "select[name=?] option[selected][value=katago]", "game[white_player]"
    assert_select "select[name=?] option[selected][value=human]", "game[black_player]"
    assert_select "input[name=?]:not([value])", "game[komi]"
  end

  test "show renders a 9x9 board of clickable points" do
    game = Game.create!
    get game_path(game)

    assert_response :success
    assert_select ".board button.point", 81
    assert_select "button.point[title=A1]"
    assert_select "button.point[title=J9]"
    assert_select ".status .stone--black[title=?]", "Black to play"
    assert_select ".scoreboard .player--highlight", /Black/
    assert_select ".scoreboard .player", /White.*Komi 6.5/m
    assert_equal [ "KataGo's move", "Ask KataGo", "Ask Claude" ], css_select(".actions button").map { |b| b.text.strip }
  end

  test "occupied points are disabled and show a stone" do
    game = Game.create!
    game.play!("E5")
    get game_path(game)

    assert_select "button.point[title=E5][disabled] .stone--black.last-move"
  end

  test "shows KataGo's move with its evaluation on one line, from the leader's side" do
    game = Game.create!
    game.play!("E5", player: "katago", evaluation: { "win_rate" => 0.38, "score_lead" => -1.3 })
    get game_path(game)

    assert_select ".status__line", 0 # the board marks the last move
    assert_select ".chat .message--katago .message__meta", /KataGo · move 1\s+E5/
    assert_select ".chat .message--katago .standing[title=?]", "White leads by 1.3" do
      assert_select ".stone--white"
      assert_select "*", /\+1\.3\s+62%/
    end
    assert_select ".chat .message--katago .message__body", 0
  end

  test "a computer move's comment still shows as text" do
    game = Game.create!
    game.play!("E5", player: "claude", comment: "Taking the center.")
    get game_path(game)

    assert_select ".chat .message--claude .message__body", text: "Taking the center."
  end

  test "the chat knows its newest message, so a new one can scroll into view" do
    game = Game.create!
    message = game.messages.create!(role: "claude", body: "Hi.", move_number: 0)
    get game_path(game)

    assert_select "#chat-log[data-controller=chat][data-chat-latest-message-value=?]", message.id.to_s
    assert_select "#chat-log ##{ActionView::RecordIdentifier.dom_id(message)}"
  end

  test "the banner offers a new game on every page, in a dialog" do
    game = Game.create!

    [ root_path, game_path(game) ].each do |path|
      get path
      assert_select "header.topbar button[commandfor=new-game][command=show-modal]", text: "New game"
      assert_select "dialog#new-game[data-turbo-permanent] form[action=?][data-turbo=false]", games_path do
        assert_select "button[commandfor=new-game][command=close]", text: "Cancel"
        assert_select "input[type=submit][value=?]", "Start game"
      end
      assert_select "dialog#new-game #new-game-title[autofocus][tabindex='-1']"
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

  test "a new game where KataGo plays first starts its move" do
    assert_enqueued_with(job: ComputerMoveJob) do
      post games_path, params: { game: { board_size: 9, handicap: 0, komi: "", black_player: "katago", white_player: "human" } }
    end
  end

  test "handing the color to move to KataGo starts its turn; handing it back stops autoplay" do
    game = Game.create!

    assert_enqueued_with(job: ComputerMoveJob, args: [ game, "katago" ]) do
      patch game_path(game), params: { game: { black_player: "katago" } }
    end
    assert_redirected_to game_path(game)
    assert_equal "katago", game.reload.black_player

    patch game_path(game), params: { game: { black_player: "human" } }
    assert_equal "human", game.reload.black_player
  end

  test "the player cards show who plays each color" do
    game = Game.create!(white_player: "katago")
    get game_path(game)

    assert_select ".player .seat button[aria-pressed=true][value=human][name=?]", "game[black_player]"
    assert_select ".player .seat button[aria-pressed=true][value=katago][name=?]", "game[white_player]"
  end

  test "the board and Pass are disabled while it's KataGo's turn" do
    game = Game.create!(black_player: "katago")
    get game_path(game)

    assert_select ".board button.point:not([disabled])", 0
    assert_select ".board-actions form[action=?] button[disabled]", game_moves_path(game)
  end

  test "a resigned game shows the result and isn't counted" do
    game = Game.create!(white_player: "katago")
    post game_resignation_path(game)
    follow_redirect!

    assert_select ".scoreboard__result", /Game over · wins by resignation/ do
      assert_select ".stone--white[title=?]", "White wins"
    end
    assert_select ".player--highlight", /KataGo/
    assert_select ".player:not(.player--highlight)", /You\s*Resigned/
    assert_select "form[action=?]", game_score_path(game), 0
    get root_path
    assert_select ".games td", /W\+R/
  end

  test "pages ask Turbo to morph on refresh and keep the scroll position" do
    get game_path(Game.create!)

    assert_select "head meta[name=turbo-refresh-method][content=morph]"
    assert_select "head meta[name=turbo-refresh-scroll][content=preserve]"
  end
end
