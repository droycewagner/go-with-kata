require "test_helper"

class GameTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup { @game = Game.create! }

  test "defaults to a 9x9 game in progress with black to play" do
    assert_equal 9, @game.board_size
    assert_equal 6.5, @game.komi
    assert @game.playing?
    assert_equal "black", @game.next_color
  end

  test "rejects unsupported board sizes" do
    assert_not Game.new(board_size: 10).valid?
  end

  test "players alternate and moves are numbered" do
    @game.play!("E5")
    @game.play!("c3")

    assert_equal [ [ 1, "black", "E5" ], [ 2, "white", "C3" ] ],
      @game.moves.map { |m| [ m.number, m.color, m.coordinate ] }
    assert_equal "black", @game.next_color
  end

  test "rebuilds the board from its moves" do
    @game.play!("E5")
    @game.play!("C3")

    board = @game.reload.board
    assert_equal :black, board.at("E5")
    assert_equal :white, board.at("C3")
  end

  test "rejects an illegal move without recording it" do
    @game.play!("E5")

    assert_raises(Go::IllegalMove) { @game.play!("E5") }
    assert_raises(Go::IllegalMove) { @game.play!("Z9") }
    assert_equal 1, @game.moves.count
  end

  test "two passes in a row end the game and start scoring" do
    @game.play!("E5")
    @game.play!("pass")
    assert @game.playing?

    assert_enqueued_with(job: ScoreGameJob, args: [ @game ]) { @game.play!("PASS") }
    assert @game.scoring?
    assert_raises(Game::NotAllowed, match: /over/) { @game.play!("C3") }
  end

  test "a finished game without a score can be counted again" do
    @game.update!(status: :finished, result: "Both players passed")

    assert @game.scoreable?
    assert_enqueued_with(job: ScoreGameJob) { @game.request_score! }
    assert @game.scoring?
    assert_raises(Game::NotAllowed, match: /already/) { @game.request_score! }
  end

  test "a game stuck in scoring can be counted again" do
    @game.update!(status: :scoring, scoring_since: Time.current)
    assert_not @game.scoreable?

    @game.update_columns(scoring_since: 2.minutes.ago)
    assert @game.scoreable?
  end

  test "chat activity doesn't hide a stuck count" do
    @game.update!(status: :scoring, scoring_since: 2.minutes.ago)
    @game.messages.create!(role: "claude", body: "Good game.", move_number: 0)

    assert @game.reload.scoreable?
    assert_enqueued_with(job: ScoreGameJob) { @game.request_score! }
  end

  test "two passes record when counting started" do
    travel_to Time.zone.local(2026, 11, 27, 14, 0) do
      @game.play!("pass")
      @game.play!("pass")
    end

    assert_equal Time.zone.local(2026, 11, 27, 14, 0), @game.reload.scoring_since
  end

  test "knows when the current wait times out" do
    freeze_time do
      assert_nil @game.wait_ends_at

      @game.update!(thinking_since: Time.current, thinking_player: "katago")
      assert_equal Time.current + KataGo::MovePicker.max_duration, @game.wait_ends_at

      @game.update!(thinking_since: nil, thinking_player: nil, status: :scoring, scoring_since: Time.current)
      assert_equal Time.current + Game::SCORING_TIMEOUT, @game.wait_ends_at

      @game.update!(scoring_since: 2.minutes.ago)
      assert_nil @game.wait_ends_at # stuck: "Count the score" shows instead
    end
  end

  test "a handicap game starts with black's stones, and white moves first" do
    game = Game.create!(handicap: 3, komi: 0.5)

    assert_equal %i[black black black], %w[G7 C3 G3].map { |c| game.board.at(c) }
    assert_equal "white", game.next_color
    game.play!("C7")
    assert_equal [ "white", "black" ], [ game.moves.last.color, game.next_color ]
    assert_equal "white", game.color_of_move(1)
    assert_raises(Go::IllegalMove) { game.play!("G7") } # occupied by a handicap stone
  end

  test "continue! asks KataGo only when it plays the color to move" do
    assert_no_enqueued_jobs(only: ComputerMoveJob) { @game.continue! }

    @game.update!(black_player: "katago")
    assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ]) { @game.continue! }
    assert_no_enqueued_jobs(only: ComputerMoveJob) { @game.continue! } # already thinking
  end

  test "the human can't move on a human-like KataGo's turn" do
    with_human_model { @game.update!(black_player: "katago_10k") }

    assert_raises(Game::NotAllowed, match: /KataGo 10k's turn/) { @game.play!("E5") }
    assert_equal "KataGo 10k", @game.tap { it.update_columns(thinking_since: Time.current, thinking_player: "katago_10k") }.thinking_player_name
  end

  test "KataGo stops playing itself after an unreasonably long game" do
    @game.update!(black_player: "katago", white_player: "katago")
    (2 * 81).times { |i| Move.create!(game: @game, number: i + 1, color: @game.color_of_move(i + 1), coordinate: "pass") }

    assert_no_enqueued_jobs(only: ComputerMoveJob) { @game.reload.continue! }
    assert_match(/stopped playing automatically after 162 moves/, @game.move_error)
  end

  test "resigning ends the game for the human's color, without a score" do
    @game.update!(white_player: "katago")
    @game.play!("E5")
    @game.resign!

    assert @game.finished?
    assert_equal [ "black", "White wins by resignation" ], [ @game.resigned_by, @game.result ]
    assert_not @game.scoreable?
    assert_raises(Game::NotAllowed, match: /over/) { @game.resign! }
  end

  test "the resigning color is the human's, or the one to move between two humans" do
    assert_equal "black", @game.resigning_color
    @game.play!("E5")
    assert_equal "white", @game.resigning_color

    @game.update!(white_player: "katago")
    assert_equal "black", @game.resigning_color
    @game.update!(black_player: "katago")
    assert_nil @game.resigning_color
    assert_raises(Game::NotAllowed, match: /only KataGo/) { @game.resign! }
  end

  test "the winner comes from a resignation or the count" do
    totals = ->(black, white) { { "black" => { "total" => black }, "white" => { "total" => white } } }

    assert_nil @game.winner # still playing
    assert_equal [ "white", 2.5 ], Game.new(status: :finished, score: totals[5.0, 7.5]).then { [ it.winner, it.winning_margin ] }
    assert_equal [ nil, 0 ], Game.new(status: :finished, score: totals[6.0, 6.0]).then { [ it.winner, it.winning_margin ] }
    assert_equal [ "black", nil ], Game.new(status: :finished, resigned_by: "white").then { [ it.winner, it.winning_margin ] }
    assert_nil Game.new(status: :finished, result: "Both players passed").winner # not counted
  end

  test "KataGo's move plays as the KataGo in the seat, or at full strength for a human" do
    assert_equal "katago", @game.katago_to_move
    with_human_model { @game.update!(black_player: "katago_10k") }
    assert_equal "katago_10k", @game.katago_to_move
  end

  test "komi defaults to 6.5, or 0.5 with a handicap" do
    assert_equal [ 6.5, 0.5 ], [ Game.default_komi(0), Game.default_komi("2") ]
  end

  test "a game in progress can't be counted" do
    assert_raises(Game::NotAllowed, match: /isn't over/) { @game.request_score! }
  end

  test "requesting a computer move locks the game and queues the job" do
    assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ]) { @game.request_move!("katago") }

    assert @game.thinking?
    assert_equal "KataGo", @game.thinking_player_name
    assert_raises(Game::NotAllowed, match: /KataGo is already thinking/) { @game.request_move!("katago_10k") }
    assert_raises(Game::NotAllowed, match: /KataGo is still thinking/) { @game.play!("E5") }
    assert_nothing_raised { @game.play!("E5", player: "katago") }
  end

  test "a turn that never finished expires" do
    @game.update!(thinking_player: "claude", thinking_since: (Claude::Chat.max_duration + 1.minute).ago)

    assert_not @game.thinking?
    assert_nothing_raised { @game.request_move!("katago") }
  end

  test "finishing a turn unlocks the game and keeps any error" do
    @game.request_advice!
    @game.finish_turn!(error: "API Error: 529 Overloaded", action: "answer")

    assert_not @game.thinking?
    assert_equal "Claude couldn't answer: API Error: 529 Overloaded", @game.move_error
  end

  test "KataGo can't move in a finished game" do
    @game.update!(status: :finished)
    assert_raises(Game::NotAllowed, match: /over/) { @game.request_move!("katago") }
  end

  test "only KataGo players are asked for moves" do
    assert_raises(ArgumentError) { @game.request_move!("gnugo") }
    assert_raises(ArgumentError) { @game.request_move!("claude") }
  end

  test "a move chosen for another position isn't played" do
    @game.play!("E5")

    assert_raises(Game::NotAllowed, match: /position changed/) { @game.play!("C3", player: "katago", number: 1) }
    assert_nothing_raised { @game.play!("C3", player: "katago", number: 2) }
  end

  test "human-like KataGo players need the human model, unless the game already has one" do
    game = Game.new(white_player: "katago_10k")
    assert_not game.valid?
    assert_match(/human model/, game.errors[:white_player].first)
    assert with_human_model { game.valid? }

    with_human_model { game.save! }
    assert game.reload.valid? # the model was removed later: the game still loads and saves
  end

  test "a move clears the last error" do
    @game.update!(move_error: "KataGo couldn't move: timeout")
    @game.play!("E5")

    assert_nil @game.reload.move_error
  end

  test "accepts pass with stray whitespace" do
    assert @game.play!(" pass ").pass?
  end

  test "komi must be a multiple of 0.5, within KataGo's limits" do
    assert Game.new(komi: 7.5).valid?
    assert_not Game.new(komi: 6.3).valid?
    assert Game.new(komi: -400).valid?
    assert_not Game.new(komi: 400.5).valid?
  end

  # These tests load the game twice, like two requests (or a request and a
  # job) holding their own copies.
  test "a move from an earlier copy of the game sees a resignation made since" do
    stale = Game.find(@game.id)
    @game.resign!

    assert_raises(Game::NotAllowed, match: /over/) { stale.play!("E5") }
    assert_empty @game.moves.reload
  end

  test "a move from an earlier copy of the game follows the moves made since" do
    stale = Game.find(@game.id).tap { it.moves.load }
    @game.play!("C3")

    assert_equal [ 2, "white" ], stale.play!("E5").then { [ it.number, it.color ] }
  end

  test "two passes switch to counting in the same transaction as the second pass" do
    @game.play!("pass")
    stale = Game.find(@game.id).tap { it.moves.load }
    @game.play!("pass") # the game is now being counted

    assert_raises(Game::NotAllowed, match: /over/) { stale.play!("E5") }
  end

  test "a count that finished since the page loaded isn't redone" do
    @game.update!(status: :scoring, scoring_since: 2.minutes.ago)
    stale = Game.find(@game.id)
    @game.update!(status: :finished, score: { "black" => { "total" => 1 }, "white" => { "total" => 2 } })

    assert_raises(Game::NotAllowed, match: /already/) { stale.request_score! }
    assert @game.reload.finished?
  end

  test "two copies of the game can't both start a computer turn" do
    stale = Game.find(@game.id)
    @game.request_move!("katago")

    # The stale copy doesn't know KataGo is thinking; the compare-and-swap does.
    assert_not stale.thinking?
    assert_raises(Game::NotAllowed, match: /already thinking/) { stale.request_move!("katago") }
  end

  test "two copies of the game can't both start counting" do
    @game.update!(status: :finished, result: "Both players passed")
    stale = Game.find(@game.id)
    @game.request_score!

    assert_raises(Game::NotAllowed, match: /already being counted/) { stale.request_score! }
  end

  test "a late count or a late failure doesn't overwrite a finished game" do
    %w[pass pass].each { |move| @game.play!(move) }
    @game.update!(status: :finished, result: "Black resigned", resigned_by: "black")

    with_fake_katago("score") { KataGo::Scorer.new(@game).score! }
    @game.scoring_failed!("too late")
    @game.reload

    assert_equal [ "Black resigned", nil, nil ], [ @game.result, @game.score, @game.move_error ]
  end

  test "continue! decides on the current seats, not those of the copy it's called on" do
    stale = Game.find(@game.id)
    @game.update!(black_player: "katago")

    assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ]) { stale.continue! }
  end

  test "an unrecognized thinking player doesn't count as thinking" do
    @game.update_columns(thinking_since: Time.current, thinking_player: "gnugo")

    assert_not @game.thinking?
  end

  test "records when the game was last played" do
    travel_to Time.zone.local(2026, 11, 27, 14, 0) do
      @game.play!("E5")
    end

    assert_equal Time.zone.local(2026, 11, 27, 14, 0), @game.reload.last_played_at
  end

  test "asking Claude locks the game and queues Claude's answer" do
    assert_enqueued_with(job: ClaudeReplyJob, args: [ @game ]) { @game.request_advice! }

    assert @game.thinking?
    assert_equal "Claude", @game.thinking_player_name
    assert_raises(Game::NotAllowed, match: /Claude is already thinking/) { @game.request_move!("katago") }
  end

  test "only an Ask Claude answer counts as Claude's advice for the position" do
    @game.messages.create!(role: "claude", body: "A chat reply.", move_number: 0)
    assert_nil @game.claude_advice_entry
    assert_nothing_raised { @game.request_advice! }

    advice = @game.messages.create!(role: "claude", body: "Take the center.", move_number: 0, data: { "kind" => "advice" })
    assert_equal advice, @game.reload.claude_advice_entry
  end

  test "Ask Claude's lock lasts one Claude call" do
    freeze_time do
      @game.request_advice!

      assert_equal [ "claude", "Claude" ], [ @game.thinking_player, @game.thinking_player_name ]
      assert_equal Time.current + Claude::Chat.max_duration, @game.wait_ends_at
    end
  end

  test "Claude can't be asked in a finished game or past the rate limit" do
    with_fake_claude("chat", max_calls_per_hour: 0) do
      assert_raises(Claude::RateLimited) { @game.request_advice! }
    end

    @game.update!(status: :finished)
    assert_raises(Game::NotAllowed, match: /over/) { @game.request_advice! }
  end

  test "a chat message is posted and locks the game while Claude replies" do
    freeze_time do
      message = nil
      assert_enqueued_with(job: ClaudeReplyJob) { message = @game.chat!("  What now?  ") }

      assert_equal [ "user", "What now?", 0 ], [ message.role, message.body, message.move_number ]
      assert_equal [ "claude", "Claude" ], [ @game.thinking_player, @game.thinking_player_name ]
      assert_equal Time.current + Claude::Chat.max_duration, @game.wait_ends_at
      assert_raises(Game::NotAllowed, match: /Claude is already thinking/) { @game.chat!("Hello?") }
    end
  end

  test "a chat message isn't sent if it's blank, the game is over, or past the rate limit" do
    assert_raises(ActiveRecord::RecordInvalid) { @game.chat!(" ") }
    assert_not @game.thinking?

    with_fake_claude("chat", max_calls_per_hour: 0) do
      assert_raises(Claude::RateLimited) { @game.chat!("Hi") }
    end

    @game.update!(status: :finished)
    assert_raises(Game::NotAllowed, match: /over/) { @game.chat!("Hi") }
    assert_empty @game.messages
  end

  test "board_after replays the first moves, from the handicap stones" do
    game = Game.create!(handicap: 2, komi: 0.5)
    game.play!("E5")
    game.play!("D4")

    assert_equal 2, game.board_after(0).to_s.count("X")
    assert_equal [ 3, 1 ], [ game.board_after(2).to_s.count("X"), game.board_after(2).to_s.count("O") ]
    assert_equal game.board.to_s, game.board_after(2).to_s
  end

  test "the chat interleaves computer moves and Claude's answers in game order" do
    @game.play!("E5", player: "katago")
    @game.play!("C3", player: "katago")
    # Created last, but about the position after move 1.
    @game.messages.create!(role: "claude", body: "Approach.", move_number: 1)

    entries = @game.reload.chat_entries
    assert_equal [ "E5", "Approach.", "C3" ], entries.map { |e| e.try(:coordinate) || e.body }
  end
end
