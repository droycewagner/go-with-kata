class Move < ApplicationRecord
  PLAYER_NAMES = {
    "human" => "You", "claude" => "Claude", "katago" => "KataGo",
    **KataGo::MovePicker::HUMAN_RANKS.to_h { |rank| [ "katago_#{rank}", "KataGo #{rank}" ] }
  }.freeze

  belongs_to :game, touch: true, counter_cache: true

  validates :color, inclusion: { in: %w[black white] }
  validates :player, inclusion: { in: PLAYER_NAMES.keys }
  validates :number, numericality: { greater_than: 0 }
  validates :coordinate, presence: true

  def pass?
    coordinate == "pass"
  end

  def player_name
    PLAYER_NAMES.fetch(player)
  end

  # KataGo's evaluation after this move, from the leader's side:
  # { color: "black", lead: 1.3, win_rate: 0.62 }, or color nil when even.
  # (KataGo reports from black's side; win rate and lead can disagree
  # slightly, and the lead decides who's ahead.)
  def standing
    return unless evaluation

    lead, win_rate = evaluation.values_at("score_lead", "win_rate")
    return { color: nil, lead: 0, win_rate: 0.5 } if lead.zero?

    black = lead.positive?
    { color: black ? "black" : "white", lead: lead.abs, win_rate: black ? win_rate : 1 - win_rate }
  end
end
