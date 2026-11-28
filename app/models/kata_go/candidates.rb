module KataGo
  # KataGo's top candidate moves from an analysis, restated for the player
  # to move (KataGo reports win rate and score lead from black's side).
  module Candidates
    # [{ "move", "win_rate", "score_lead", "visits", "line" }], best first.
    def self.top(analysis, color:, limit: 5)
      black = color == "black"

      Array(analysis&.dig("moveInfos"))
        .select { |info| info["move"] && info["winrate"] && info["scoreLead"] }
        .sort_by { |info| info["order"] }.first(limit)
        .map do |info|
          { "move" => info["move"],
            "win_rate" => (black ? info["winrate"] : 1 - info["winrate"]).round(3),
            "score_lead" => (black ? info["scoreLead"] : -info["scoreLead"]).round(1),
            "visits" => info["visits"],
            "line" => Array(info["pv"]).first(6) }
        end
    end

    # KataGo's verdict on the position as a whole, for the player to move,
    # and how many visits the search spent: { "win_rate", "score_lead",
    # "visits" }, or nil without an analysis.
    def self.position(analysis, color:)
      root = analysis&.dig("rootInfo") or return
      black = color == "black"
      { "win_rate" => (black ? root["winrate"] : 1 - root["winrate"]).round(3),
        "score_lead" => (black ? root["scoreLead"] : -root["scoreLead"]).round(1),
        "visits" => root["visits"] }
    end
  end
end
