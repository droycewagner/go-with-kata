class Message < ApplicationRecord
  ROLES = %w[user claude].freeze

  belongs_to :game, touch: true

  validates :role, inclusion: { in: ROLES }
  validates :body, presence: true
end
