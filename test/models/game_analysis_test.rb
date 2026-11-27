require "test_helper"

class GameAnalysisTest < ActiveSupport::TestCase
  # Counts searches; answers like KataGo with the given best move.
  class CountingEngine
    attr_reader :searches

    def initialize = @searches = 0

    def analyze(_game, **)
      @searches += 1
      { "rootInfo" => { "winrate" => 0.5, "scoreLead" => 0.0 },
        "moveInfos" => [ { "order" => 0, "move" => "C3", "winrate" => 0.5, "scoreLead" => 0.0, "visits" => 100, "pv" => %w[C3] } ] }
    end
  end

  class FakeCli
    def call(*, **) = { "reply" => "C3 looks good." }
  end

  setup do
    @game = Game.create!
    @engine = CountingEngine.new
  end

  test "Ask Claude and KataGo's move on the same position share one search" do
    Claude::Advisor.new(@game, cli: FakeCli.new, engine: @engine).answer!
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
end
