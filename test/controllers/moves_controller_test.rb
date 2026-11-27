require "test_helper"

class MovesControllerTest < ActionDispatch::IntegrationTest
  setup { @game = Game.create! }

  test "plays a legal move" do
    post game_moves_path(@game), params: { coordinate: "E5" }

    assert_redirected_to game_path(@game)
    assert_equal [ "E5" ], @game.moves.pluck(:coordinate)
  end

  test "an illegal move is rejected with a message" do
    @game.play!("E5")
    post game_moves_path(@game), params: { coordinate: "E5" }

    assert_redirected_to game_path(@game)
    follow_redirect!
    assert_select ".alert", /occupied/
    assert_equal 1, @game.moves.count
  end

  test "passing twice ends the game and starts counting" do
    2.times { post game_moves_path(@game), params: { coordinate: "pass" } }
    follow_redirect!

    assert_select ".status", /Game over/
    assert_select ".activity", /counting the score/
    assert_select "button.point:not([disabled])", 0
  end

  test "a pass is announced, since it leaves no mark on the board" do
    post game_moves_path(@game), params: { coordinate: "pass" }
    follow_redirect!

    assert_select ".status__line", /Black passed/
  end

  test "KataGo answers a human move when it plays the other color" do
    @game.update!(white_player: "katago")

    assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ]) do
      post game_moves_path(@game), params: { coordinate: "E5" }
    end
    assert @game.reload.thinking?
  end

  test "the human can't move for KataGo's color" do
    @game.update!(black_player: "katago")
    post game_moves_path(@game), params: { coordinate: "E5" }
    follow_redirect!

    assert_select ".alert", /KataGo's turn/
    assert_empty @game.moves
  end
end
