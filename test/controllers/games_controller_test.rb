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
    assert_select ".chat .message--katago .message__meta--standing .leader + .standing"
    assert_select ".chat .message--katago .standing[title=?]", "White leads by 1.3" do
      assert_select ".stone--white"
      assert_select "*", /\+1\.3\s+62%/
    end
    assert_select ".chat .message--katago .message__body", 0
  end

  test "a computer move without an evaluation is still listed, without one" do
    game = Game.create!
    game.play!("E5", player: "katago_10k")
    get game_path(game)

    assert_select ".chat .message--katago_10k .message__meta", /KataGo 10k · move 1\s+E5/
    assert_select ".chat .standing", 0
  end

    test "a computer move's comment still shows as text" do
    game = Game.create!
    game.moves.create!(number: 1, color: "black", coordinate: "E5", player: "claude", comment: "Taking the center.") # Claude played, once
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

  test "handing the color to move to KataGo starts its turn; handing it back stops after that move" do
    game = Game.create!(white_player: "katago")

    assert_enqueued_with(job: ComputerMoveJob, args: [ game, "katago" ]) do
      patch game_path(game), params: { game: { black_player: "katago" } }
    end
    assert_redirected_to game_path(game)
    patch game_path(game), params: { game: { black_player: "human", white_player: "human" } }

    # The turn already under way still plays; nothing follows it.
    assert_no_enqueued_jobs(only: ComputerMoveJob) do
      with_fake_katago("best") { ComputerMoveJob.perform_now(game, "katago") }
    end
    assert_equal [ 1, false ], [ game.moves.count, game.reload.thinking? ]
  end

  test "a new handicap game with KataGo as white starts with KataGo's move" do
    assert_enqueued_jobs 1, only: ComputerMoveJob do
      post games_path, params: { game: { board_size: 9, handicap: 2, komi: "", black_player: "human", white_player: "katago" } }
    end
    game = Game.last
    assert_equal [ "white", "katago" ], [ game.next_color, game.thinking_player ]
  end

  test "a card's switch shows You or KataGo; a KataGo's half opens a menu of KataGo players" do
    game = with_human_model { Game.create!(white_player: "katago_10k") }
    with_human_model { get game_path(game) }

    black, white = css_select(".player .seat")
    assert_equal [ "true", "false" ], black.css(".seat__option").map { |b| b["aria-pressed"] }
    assert_equal %w[human katago], black.css("input[name='game[black_player]']").map { |i| i["value"] }

    katago = white.at_css("button.seat__option[popovertarget]")
    assert_equal [ "KataGo", "true", "KataGo 10k" ], [ katago.text.strip, katago["aria-pressed"], katago["title"] ]
    menu = white.at_css("##{katago["popovertarget"]}[popover]")
    assert_equal [ "Full strength", "Plays like 1d", "Plays like 10k" ], menu.css("button").map { |b| b.text.strip }
    assert_equal %w[katago katago_1d katago_10k], menu.css("input[name='game[white_player]']").map { |i| i["value"] }
    assert menu.at_css("button[aria-current=true][disabled]").text.include?("10k")
  end

  test "the New game form names each KataGo player" do
    with_human_model { get root_path }

    assert_equal [ "You", "KataGo (full strength)", "KataGo (plays like 1d)", "KataGo (plays like 10k)" ],
      css_select("#new-game select[name='game[black_player]'] option").map(&:text)
  end

  test "without the human model, KataGo's half is a plain button" do
    get game_path(Game.create!(white_player: "katago"))

    assert_select ".player .seat [popover]", 0
    assert_select ".player .seat button.seat__option[aria-pressed=true]", text: "KataGo"
  end

  test "a human-like KataGo takes over its color's turn" do
    game = Game.create!

    assert_enqueued_with(job: ComputerMoveJob, args: [ game, "katago_1d" ]) do
      with_human_model { patch game_path(game), params: { game: { black_player: "katago_1d" } } }
    end
  end

  test "a human-like KataGo can't be chosen without the human model" do
    game = Game.create!
    patch game_path(game), params: { game: { black_player: "katago_1d" } }
    follow_redirect!

    assert_select ".alert", /needs KataGo's human model/
    assert_equal "human", game.reload.black_player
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
    assert_select ".games td", /\+R/ do
      assert_select ".stone--white[title=?]", "White wins"
    end
  end

  test "pages ask Turbo to morph on refresh and keep the scroll position" do
    get game_path(Game.create!)

    assert_select "head meta[name=turbo-refresh-method][content=morph]"
    assert_select "head meta[name=turbo-refresh-scroll][content=preserve]"
  end

  test "players can't change once the game is over" do
    game = Game.create!(white_player: "katago", status: :finished, resigned_by: "black")
    patch game_path(game), params: { game: { white_player: "human" } }
    follow_redirect!

    assert_select ".alert", /Players can't change once the game is over/
    assert_equal "katago", game.reload.white_player
  end

  test "the status line is always on the page, empty while nothing is under way" do
    get game_path(Game.create!)

    assert_select "html[lang=en]"
    assert_select "p[role=status]", text: ""
  end

  test "the New game page and the dialog's copy of the form don't share ids" do
    get new_game_path

    ids = css_select("[id]").map { |element| element["id"] }
    assert_empty ids.tally.select { |_, count| count > 1 }.keys
    assert_select "#new-game #new-game_game_komi[aria-describedby=new-game-komi-hint]"
    assert_select "#new-game #new-game-komi-hint"
  end

  test "old browsers get the unsupported page; Firefox on a recent iPhone doesn't" do
    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 13_4) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.5 Safari/605.1.15" }
    assert_response :not_acceptable

    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) FxiOS/146.0 Mobile/15E148 Safari/605.1.15" }
    assert_response :success

    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36" }
    assert_response :success
  end

  test "pages carry the app's name in the title and the banner" do
    game = Game.create!
    get game_path(game)

    assert_select "title", "Game #{game.id} · Go with Kata"
    assert_select "header.topbar .brand", /Go with Kata/
  end

  test "Export downloads the game as SGF, during and after the game" do
    game = Game.create!
    game.play!("E5")
    get game_path(game)
    assert_select ".board-actions a.export[href=?]", game_path(game, format: :sgf)

    get game_path(game, format: :sgf)
    assert_equal "application/x-go-sgf", response.media_type
    assert_equal %(attachment; filename="game-#{game.id}.sgf"; filename*=UTF-8''game-#{game.id}.sgf), response.headers["Content-Disposition"]
    assert_includes response.body, ";B[ee])"

    game.update!(status: :finished, resigned_by: "white", result: "Black wins by resignation")
    get game_path(game)
    assert_select ".board-actions a.export"
    assert_select ".board-actions form", 0
  end

  test "playback shows an earlier position, read-only, and steps from there" do
    game = Game.create!
    %w[E5 C3 G7].each { game.play!(it) }

    get game_path(game, move: 1)
    assert_select ".board .stone:not(.stone--ghost)", 1
    assert_select ".board .last-move", 1
    assert_select ".board button.point:not([disabled])", 0
    assert_select ".board-actions form[action=?] button[disabled]", game_moves_path(game) # Pass
    assert_select ".playback__count", "1 / 3"
    assert_select ".playback a[href=?][data-turbo-action=replace]", game_path(game, move: 0)
    assert_select ".playback a[href=?]", game_path(game, move: 2)
    assert_select ".playback a[href=?]", game_path(game) # the live game has no parameter

    get game_path(game)
    assert_select ".board .stone:not(.stone--ghost)", 3
    assert_select ".board button.point:not([disabled])", 78
    assert_select ".playback__count", "3 / 3"
    assert_select ".playback button[disabled]", 2 # Next and Current

    get game_path(game, move: 99)
    assert_select ".playback__count", "3 / 3"
  end

  test "playback of a counted game shows territory only on the final position" do
    game = Game.create!
    game.play!("E5")
    game.update!(status: :finished, score: { "black" => { "total" => 81 }, "white" => { "total" => 6.5 },
      "territory" => { "black" => %w[A1] }, "dead_stones" => [] })

    get game_path(game)
    assert_select ".board .territory", 1
    get game_path(game, move: 0)
    assert_select ".board .territory", 0
  end

  test "the New game form offers every board size, and a 19x19 board has a touch-friendly board controller" do
    get new_game_path
    assert_equal %w[9×9 13×13 19×19], css_select("select[name='game[board_size]'] option").map(&:text).uniq

    game = Game.create!(board_size: 19, handicap: 9, komi: 0.5)
    get game_path(game)
    assert_select ".board[data-controller=board] button.point[data-coordinate]", 361
    assert_select ".board .stone--black", 9
  end
end
