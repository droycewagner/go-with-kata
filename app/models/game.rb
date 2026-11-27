class Game < ApplicationRecord
  BOARD_SIZES = [ 9, 13, 19 ].freeze
  COMPUTER_PLAYERS = %w[claude katago].freeze

  has_many :moves, -> { order(:number) }, dependent: :destroy
  has_many :claude_calls, dependent: :nullify

  enum :status, { playing: "playing", finished: "finished" }, default: :playing

  validates :board_size, inclusion: { in: BOARD_SIZES }
  validates :komi, numericality: true
  validate :komi_is_a_multiple_of_a_half

  broadcasts_refreshes

  def self.move_picker(player)
    case player.to_s
    when "claude" then Claude::MovePicker
    when "katago" then KataGo::MovePicker
    else raise ArgumentError, "unknown computer player #{player.inspect}"
    end
  end

  def board
    moves.reduce(Go::Board.new(board_size)) { |board, move| board.play(move.color, move.coordinate) }
  end

  def next_color
    moves.size.even? ? "black" : "white"
  end

  def last_move
    moves.last
  end

  def play!(coordinate, player: "human", comment: nil)
    raise Go::IllegalMove, "the game is over" if finished?
    raise Go::IllegalMove, "#{thinking_player_name} is still thinking" if thinking? && player != thinking_player

    color = next_color
    coordinate = normalize(coordinate)
    board.play(color, coordinate) # raises Go::IllegalMove

    transaction do
      move = moves.create!(number: moves.size + 1, color: color, coordinate: coordinate,
        player: player, comment: comment)
      update!(move_error: nil) if move_error?
      update!(status: :finished, result: "Both players passed") if two_passes_in_a_row?
      move
    end
  rescue ActiveRecord::RecordNotUnique
    raise Go::IllegalMove, "another move was just played; reload and try again"
  end

  def thinking?
    thinking_since.present? && thinking_since > Game.move_picker(thinking_player).max_duration.ago
  end

  def thinking_player_name
    Move::PLAYER_NAMES[thinking_player]
  end

  def request_move!(player)
    raise ArgumentError, "unknown computer player #{player.inspect}" unless player.in?(COMPUTER_PLAYERS)
    raise Go::IllegalMove, "the game is over" if finished?
    raise Go::IllegalMove, "#{thinking_player_name} is already thinking" if thinking?
    ClaudeCall.check_rate_limit! if player == "claude"

    # Only succeeds if nobody else claimed the turn since we loaded this game,
    # so two quick clicks can't both start one.
    claimed = Game.where(id: id, thinking_since: thinking_since)
      .update_all(thinking_since: Time.current, thinking_player: player, move_error: nil, updated_at: Time.current)
    raise Go::IllegalMove, "another player is already thinking" if claimed.zero?

    reload
    ComputerMoveJob.perform_later(self, player)
  end

  def finish_turn!(error: nil)
    message = "#{thinking_player_name} couldn't move: #{error}" if error
    update!(thinking_since: nil, thinking_player: nil, move_error: message)
  end

  private

  def normalize(coordinate)
    return "pass" if coordinate.to_s.strip.casecmp?("pass")
    Go::Coordinate.to_s(Go::Coordinate.parse(coordinate, board_size))
  end

  def komi_is_a_multiple_of_a_half
    errors.add(:komi, "must be a multiple of 0.5") if komi && !(komi * 2).frac.zero?
  end

  def two_passes_in_a_row?
    last_two = moves.last(2)
    last_two.size == 2 && last_two.all?(&:pass?)
  end
end
