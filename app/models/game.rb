class Game < ApplicationRecord
  BOARD_SIZES = [ 9, 13, 19 ].freeze

  has_many :moves, -> { order(:number) }, dependent: :destroy
  has_many :claude_calls, dependent: :nullify

  enum :status, { playing: "playing", finished: "finished" }, default: :playing

  validates :board_size, inclusion: { in: BOARD_SIZES }

  broadcasts_refreshes

  def board
    moves.reduce(Go::Board.new(board_size)) { |board, move| board.play(move.color, move.coordinate) }
  end

  def next_color
    moves.size.even? ? "black" : "white"
  end

  def last_move
    moves.last
  end

  def play!(coordinate, by_claude: false, comment: nil)
    raise Go::IllegalMove, "the game is over" if finished?
    raise Go::IllegalMove, "Claude is still thinking" if claude_thinking? && !by_claude

    color = next_color
    coordinate = normalize(coordinate)
    board.play(color, coordinate) # raises Go::IllegalMove

    transaction do
      move = moves.create!(number: moves.size + 1, color: color, coordinate: coordinate,
        by_claude: by_claude, comment: comment)
      update!(claude_error: nil) if claude_error?
      update!(status: :finished, result: "Both players passed") if two_passes_in_a_row?
      move
    end
  end

  def claude_thinking?
    claude_requested_at.present? && claude_requested_at > Claude::MovePicker.max_duration.ago
  end

  def request_claude_move!
    raise Go::IllegalMove, "the game is over" if finished?
    ClaudeCall.check_rate_limit!

    # A single UPDATE, so two quick clicks can't both start a turn. A turn
    # that never finished (e.g. the server was killed) expires.
    claimed = Game.where(id: id)
      .where("claude_requested_at IS NULL OR claude_requested_at < ?", Claude::MovePicker.max_duration.ago)
      .update_all(claude_requested_at: Time.current, claude_error: nil, updated_at: Time.current)
    raise Go::IllegalMove, "Claude is already thinking" if claimed.zero?

    reload
    ClaudeMoveJob.perform_later(self)
  end

  def finish_claude_turn!(error: nil)
    update!(claude_requested_at: nil, claude_error: error)
  end

  private

  def normalize(coordinate)
    return "pass" if coordinate.to_s.strip.casecmp?("pass")
    Go::Coordinate.to_s(Go::Coordinate.parse(coordinate, board_size))
  end

  def two_passes_in_a_row?
    last_two = moves.last(2)
    last_two.size == 2 && last_two.all?(&:pass?)
  end
end
