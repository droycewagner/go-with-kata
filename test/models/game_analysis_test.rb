require "test_helper"

class GameAnalysisTest < ActiveSupport::TestCase
  # Counts searches; answers like KataGo with the given best move.
  class CountingEngine
    attr_reader :searches

    attr_reader :visits

    def initialize
      @searches = 0
      @visits = []
    end

    def analyze(game, max_visits:, include_ownership: false, **)
      @searches += 1
      @visits << max_visits
      { "rootInfo" => { "winrate" => 0.5, "scoreLead" => 0.0 },
        "moveInfos" => [ { "order" => 0, "move" => "C3", "winrate" => 0.5, "scoreLead" => 0.0, "visits" => 100, "pv" => %w[C3] } ],
        "ownership" => (Array.new(game.board_size**2, 0.0) if include_ownership) }.compact
    end
  end

  class FakeCli
    def stream(*, **) = "C3 looks good."
  end

  setup do
    @game = Game.create!
    @engine = CountingEngine.new
  end

  test "Ask Claude and KataGo's move on the same position share one search" do
    Claude::Chat.new(@game, cli: FakeCli.new, engine: @engine).advise!
    move = KataGo::MovePicker.new(@game.reload, engine: @engine).play!

    assert_equal 1, @engine.searches
    assert_equal "C3", move.coordinate
  end

  test "a new position gets a new search" do
    @game.katago_analysis(engine: @engine)
    @game.play!("E5")
    @game.katago_analysis(engine: @engine)

    assert_equal 2, @engine.searches
  end

  test "a saved search with fewer visits than configured is redone" do
    @game.update_columns(analysis: { "move_number" => 0, "visits" => 10, "answer" => {} })
    @game.katago_analysis(engine: @engine)

    assert_equal 1, @engine.searches
    assert_equal Rails.configuration.x.katago.max_visits, @game.reload.analysis["visits"]
  end

  test "on 19x19 the analysis searches more, and KataGo's move reuses it" do
    game = Game.create!(board_size: 19)
    game.katago_analysis(engine: @engine)
    KataGo::MovePicker.new(game.reload, engine: @engine).play!

    assert_equal [ 400 ], @engine.visits
  end

  test "on 19x19 KataGo's move searches less, and the analysis then searches again" do
    game = Game.create!(board_size: 19, black_player: "katago")
    game.katago_analysis(engine: @engine, visits: Rails.configuration.x.katago.max_visits)
    game.katago_analysis(engine: @engine)

    assert_equal [ 100, 400 ], @engine.visits
  end

  test "the analysis includes KataGo's ownership estimate, and an old one without it is redone" do
    @game.update_columns(analysis: { "move_number" => 0, "visits" => 400, "answer" => { "moveInfos" => [] } })

    assert_equal 81, @game.katago_analysis(engine: @engine)["ownership"].size
    assert_equal 1, @engine.searches
    @game.katago_analysis(engine: @engine)
    assert_equal 1, @engine.searches # saved, with ownership this time
  end
end
