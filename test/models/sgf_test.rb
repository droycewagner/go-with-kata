require "test_helper"

class SgfTest < ActiveSupport::TestCase
  setup do
    @game = Game.create!(white_player: "katago", created_at: Time.zone.local(2026, 11, 27, 12))
  end

  test "records the game's setup and moves, with SGF's top-left coordinates" do
    @game.play!("C3")
    @game.play!("pass", player: "katago")
    @game.play!("J9")

    assert_equal "(;FF[4]GM[1]CA[UTF-8]AP[Go with Kata]GN[Game #{@game.id}]DT[2026-11-27]SZ[9]KM[6.5]RU[Japanese]" \
      "PB[You]PW[KataGo];B[cg];W[];B[ia])\n", Sgf.new(@game).to_s
  end

  test "handicap stones are set up before white's first move" do
    game = Game.create!(handicap: 2, komi: 0.5)
    game.play!("E5")

    sgf = Sgf.new(game).to_s
    assert_includes sgf, "KM[0.5]"
    assert_includes sgf, "HA[2]"
    assert_includes sgf, "AB[gc][cg]" # G7 and C3
    assert_includes sgf, ";W[ee])"
  end

  test "results in SGF's notation" do
    assert_no_match(/RE\[/, Sgf.new(@game).to_s)

    @game.update!(status: :finished, resigned_by: "black")
    assert_includes Sgf.new(@game).to_s, "RE[W+R]"

    @game.update!(resigned_by: nil, score: { "black" => { "total" => 30 }, "white" => { "total" => 27.5 } })
    assert_includes Sgf.new(@game).to_s, "RE[B+2.5]"
  end

  test "KataGo's evaluations and the chat become comments on the move they follow" do
    @game.messages.create!(role: "user", body: "Where should I start?", move_number: 0)
    @game.play!("E5")
    @game.play!("C3", player: "katago", evaluation: { "score_lead" => 1.34, "win_rate" => 0.62 })
    @game.messages.create!(role: "claude", body: "Approach [C3] at C5 \\ or D3.", move_number: 2)

    sgf = Sgf.new(@game).to_s
    assert_includes sgf, "PW[KataGo]C[You: Where should I start?];B[ee];"
    assert_includes sgf, ";W[cg]C[KataGo: B+1.3, 62%\n\nClaude: Approach [C3\\] at C5 \\\\ or D3.])"
  end
end
