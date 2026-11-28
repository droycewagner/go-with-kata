require "test_helper"

class KatagoCandidatesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!
    @game.play!("D4")
  end

  def ask_katago
    with_fake_katago("best") { post game_katago_candidates_path(@game) }
    follow_redirect!
  end

  test "posts KataGo's candidates for the player to move, with playable moves" do
    ask_katago

    message = @game.messages.last
    assert_equal [ "katago", 1, "white" ], [ message.role, message.move_number, message.data["color"] ]
    # The fake reports from black's point of view: E5 at 62% and +1.2 for black.
    assert_equal({ "move" => "E5", "win_rate" => 0.38, "score_lead" => -1.2, "visits" => 70, "line" => %w[E5 C3] },
      message.candidates.first)
    assert_equal({ "win_rate" => 0.38, "score_lead" => 1.3, "visits" => 1234 }, message.position)

    assert_select ".chat .message--katago .message__meta", /KataGo · after move 1/
    assert_select ".chat .candidates button.candidate", 2
    assert_select ".chat .candidates button.candidate[data-board-preview=E5]"
    assert_select ".chat .candidates tr", /E5\s*38%\s*−1.2\s*70\s*E5 C3/
    assert_select ".chat .candidates caption", /White to play: \+1\.3, 38% · 1,234 visits/
  end

  test "a candidate plays its move when clicked" do
    ask_katago
    post game_moves_path(@game), params: { coordinate: "E5" }

    assert_equal [ "D4", "E5" ], @game.moves.reload.pluck(:coordinate)
  end

  test "candidates from an earlier position are shown but not playable" do
    ask_katago
    @game.play!("C3")
    get game_path(@game)

    assert_select ".chat .candidates tr", /E5/
    assert_select ".chat .candidates button.candidate", 0
  end

  test "candidates are disabled while Claude replies" do
    ask_katago
    @game.chat!("Which one?")
    get game_path(@game)

    assert_select ".chat .candidates button.candidate[disabled]", 2
  end

  test "candidates aren't playable on KataGo's turn" do
    ask_katago
    @game.update_columns(white_player: "katago") # e.g. after KataGo's turn failed
    get game_path(@game)

    assert_select ".chat .candidates button.candidate", 0
  end

  test "reuses the saved analysis for the position" do
    @game.update_columns(analysis: { "move_number" => 1, "visits" => Rails.configuration.x.katago.max_visits,
      "answer" => { "moveInfos" => [ { "order" => 0, "move" => "G7", "winrate" => 0.5, "scoreLead" => 0.0, "visits" => 9, "pv" => %w[G7] } ],
                    "ownership" => Array.new(81, 0.0) } })
    with_fake_katago("crash") { post game_katago_candidates_path(@game) }

    assert_equal "G7", @game.messages.last.candidates.first["move"]
  end

  test "asking again for the same position adds nothing, and the button is disabled" do
    ask_katago
    assert_select ".actions form[action=?] button[disabled]", game_katago_candidates_path(@game)

    ask_katago
    assert_equal 1, @game.messages.where(role: "katago").count

    @game.play!("C3")
    get game_path(@game)
    assert_select ".actions form[action=?] button:not([disabled])", game_katago_candidates_path(@game)
  end

  test "the database keeps one KataGo entry per position" do
    @game.messages.create!(role: "katago", move_number: 1, body: "Top moves", data: {})

    assert_raises(ActiveRecord::RecordNotUnique) do
      Message.create!(game: @game, role: "katago", move_number: 1, body: "Top moves again", data: {})
    end
  end

  test "KataGo can't be asked once the game is over" do
    @game.update!(status: :finished, resigned_by: "black")
    ask_katago

    assert_select ".alert", /Can't ask KataGo: the game is over/
    assert_empty @game.messages
  end
end
