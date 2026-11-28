class Message < ApplicationRecord
  AUTHORS = { "user" => "You", "claude" => "Claude", "katago" => "KataGo" }.freeze
  # Room for Claude's longer explanations (about 1,000 words).
  MAX_LENGTH = 6000

  belongs_to :game, touch: true

  validates :role, inclusion: { in: AUTHORS.keys }
  validates :body, presence: true, length: { maximum: MAX_LENGTH }

  def author_name = AUTHORS.fetch(role)

  # KataGo's candidates ("Ask KataGo"), from the point of view of the player
  # who was to move: [{ "move", "win_rate", "score_lead", "visits", "line" }].
  def candidates = Array(data&.dig("candidates"))

  # KataGo's verdict on the whole position with Ask KataGo's candidates:
  # { "win_rate", "score_lead", "visits" } for the player to move. Older
  # messages don't have it.
  def position = data&.dig("position")

  # An "Ask Claude" answer, as opposed to a reply in the player's chat.
  def advice? = role == "claude" && data&.dig("kind") == "advice"

  # The moves KataGo suggested when Claude answered (Claude saw them).
  def katago_moves = Array(data&.dig("katago_moves"))

  # Replaces it on open pages, as Claude's reply streams in.
  def broadcast_body
    broadcast_replace_to game, partial: "games/message", locals: { message: self, game: game }
  end

  # Whether its suggestions still apply to the game's current position.
  def current? = game.playing? && move_number == game.moves.size
end
