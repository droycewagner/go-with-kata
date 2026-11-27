class Move < ApplicationRecord
  PLAYER_NAMES = { "human" => "You", "claude" => "Claude", "katago" => "KataGo" }.freeze

  belongs_to :game, touch: true

  validates :color, inclusion: { in: %w[black white] }
  validates :player, inclusion: { in: PLAYER_NAMES.keys }
  validates :number, numericality: { greater_than: 0 }
  validates :coordinate, presence: true

  def pass?
    coordinate == "pass"
  end

  def by_computer?
    player != "human"
  end

  def player_name
    PLAYER_NAMES.fetch(player)
  end
end
