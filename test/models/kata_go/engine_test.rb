require "test_helper"

class KataGo::EngineTest < ActiveSupport::TestCase
  setup do
    @game = Game.create!
    @game.play!("E5")
    @game.play!("pass")
  end

  test "sends the game as a query and returns the final answer" do
    answer = with_fake_katago("best") { KataGo::Engine.new.analyze(@game, max_visits: 50) }

    assert_equal({ "rules" => "japanese", "komi" => 6.5, "boardXSize" => 9, "boardYSize" => 9,
      "initialStones" => [], "initialPlayer" => "B",
      "moves" => [ [ "B", "E5" ], [ "W", "pass" ] ], "maxVisits" => 50 },
      answer["query"].except("id", "includeOwnership"))
    assert_equal [ "C3", "E5" ], answer["moveInfos"].pluck("move")
  end

  test "sends handicap stones, with white to move first" do
    game = Game.create!(handicap: 2, komi: 0.5)
    answer = with_fake_katago("best") { KataGo::Engine.new.analyze(game, max_visits: 50) }

    assert_equal [ [ "B", "G7" ], [ "B", "C3" ] ], answer["query"]["initialStones"]
    assert_equal "W", answer["query"]["initialPlayer"]
  end

  test "answers several queries from one process, in order, returning errors" do
    queries = [ 9, 13 ].map { |size| KataGo::Engine.query(board_size: size, komi: 6.5, moves: [], max_visits: 1) }

    answers = with_fake_katago("best") { KataGo::Engine.new.answers(queries) }
    assert_equal [ 9, 13 ], answers.map { |a| a["query"]["boardXSize"] }

    answers = with_fake_katago("error") { KataGo::Engine.new.answers(queries) }
    assert_equal [ "Illegal move 2: E5" ] * 2, answers.pluck("error")
  end

  test "raises KataGo's error for a bad query" do
    assert_raises(KataGo::Failed, match: /Illegal move/) do
      with_fake_katago("error") { KataGo::Engine.new.analyze(@game) }
    end
  end

  test "reports what KataGo printed when it crashes" do
    assert_raises(KataGo::Failed, match: /could not load model/) do
      with_fake_katago("crash") { KataGo::Engine.new.analyze(@game) }
    end
  end

  test "gives up when KataGo takes too long" do
    assert_raises(KataGo::Failed, match: /didn't answer/) do
      with_fake_katago("slow", timeout: 0.5.seconds) { KataGo::Engine.new.analyze(@game) }
    end
  end

  test "explains a missing model or executable" do
    assert_raises(KataGo::Failed, match: /KATAGO_MODEL/) do
      with_fake_katago("best", model: nil) { KataGo::Engine.new.analyze(@game) }
    end
    assert_raises(KataGo::Failed, match: /installed/) do
      with_fake_katago("best") do
        Rails.configuration.x.katago.command = "no-such-katago"
        KataGo::Engine.new.analyze(@game)
      end
    end
  end

  test "accepts colors as words, letters, or symbols" do
    moves = [ [ "black", "A1" ], [ :white, "B1" ], [ "B", "C1" ], [ "w", "D1" ] ]

    assert_equal %w[B W B W], KataGo::Engine.query(board_size: 9, komi: 6.5, moves: moves, max_visits: 1)[:moves].map(&:first)
  end
end
