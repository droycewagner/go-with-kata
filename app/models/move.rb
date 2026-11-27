class Move < ApplicationRecord
  belongs_to :game, touch: true

  validates :color, inclusion: { in: %w[black white] }
  validates :number, numericality: { greater_than: 0 }
  validates :coordinate, presence: true

  def pass?
    coordinate == "pass"
  end
end
