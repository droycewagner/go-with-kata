require "test_helper"

class ComputerMoveJobTest < ActiveJob::TestCase
  setup { @game = Game.create! }

  test "plays the computer's move and ends its turn" do
    @game.request_move!("katago")
    with_fake_katago("best") { ComputerMoveJob.perform_now(@game, "katago") }
    @game.reload

    assert_equal [ "E5", "katago" ], [ @game.last_move.coordinate, @game.last_move.player ]
    assert_not @game.thinking?
    assert_nil @game.move_error
  end

  test "records an engine error and ends its turn" do
    @game.request_move!("katago")
    with_fake_katago("crash") { ComputerMoveJob.perform_now(@game, "katago") }
    @game.reload

    assert_empty @game.moves
    assert_not @game.thinking?
    assert_match(/\AKataGo couldn't move: .*could not load model/, @game.move_error)
  end

  test "ends its turn and re-raises on an unexpected error" do
    @game.request_move!("katago")
    with_fake_katago("best") do
      Rails.configuration.x.katago.max_visits = nil
      assert_raises(KeyError) { ComputerMoveJob.perform_now(@game, "katago") }
    end

    assert_not @game.reload.thinking?
    assert_match(/something went wrong/, @game.move_error)
  end

  test "a move chosen for a position that has since changed isn't played" do
    @game.request_move!("katago")
    stale = Game.find(@game.id).tap { it.moves.load } # the job's copy
    @game.update_columns(thinking_since: 1.hour.ago)   # its lock expired...
    @game.reload.play!("C3")                          # ...and the human moved

    with_fake_katago("best") { ComputerMoveJob.perform_now(stale, "katago") }

    assert_equal [ "C3" ], @game.moves.reload.map(&:coordinate)
    assert_match(/position changed/, @game.reload.move_error)
  end

  test "a move the game refuses ends the turn with that reason" do
    @game.request_move!("katago")
    @game.update_columns(status: "finished")
    with_fake_katago("best") { ComputerMoveJob.perform_now(@game, "katago") }

    assert_equal "KataGo couldn't move: the game is over", @game.reload.move_error
    assert_nil @game.thinking_player
  end

  test "an expired turn doesn't release a newer turn's lock" do
    @game.request_advice!
    stale = Game.find(@game.id)
    @game.update_columns(thinking_since: 1.hour.ago) # Claude's turn expired...
    @game.reload.request_move!("katago")             # ...and KataGo took over

    stale.finish_turn!(error: "timeout")

    assert_equal "katago", @game.reload.thinking_player
    assert @game.thinking?
  end

  test "after its move, KataGo keeps playing a color it controls, after a pause" do
    @game.update!(black_player: "katago", white_player: "katago")
    @game.request_move!("katago")

    freeze_time do
      assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ], at: Game::AUTOPLAY_PAUSE.from_now) do
        with_fake_katago("best") { ComputerMoveJob.perform_now(@game, "katago") }
      end
    end
    assert @game.reload.thinking?
  end

  test "stops after its move when a human plays the next color" do
    @game.update!(black_player: "katago")
    @game.request_move!("katago")

    assert_no_enqueued_jobs(only: ComputerMoveJob) do
      with_fake_katago("best") { ComputerMoveJob.perform_now(@game, "katago") }
    end
    assert_not @game.reload.thinking?
  end

  test "KataGo answers at once after a move it played for a human's color" do
    @game.update!(white_player: "katago") # black is human; "KataGo's move" plays for black
    @game.request_move!("katago")

    freeze_time do
      assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ], at: Time.current) do
        with_fake_katago("best") { ComputerMoveJob.perform_now(@game, "katago") }
      end
    end
  end
end
