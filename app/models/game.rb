class Game < ApplicationRecord
  BOARD_SIZES = [ 9, 13, 19 ].freeze

  has_many :moves, -> { order(:number) }, dependent: :destroy

  enum :status, { playing: "playing", finished: "finished" }, default: :playing

  validates :board_size, inclusion: { in: BOARD_SIZES }

  def board
    moves.reduce(Go::Board.new(board_size)) { |board, move| board.play(move.color, move.coordinate) }
  end

  def next_color
    moves.size.even? ? "black" : "white"
  end

  def last_move
    moves.last
  end

  def play!(coordinate)
    raise Go::IllegalMove, "the game is over" if finished?

    color = next_color
    board.play(color, coordinate) # raises Go::IllegalMove

    transaction do
      move = moves.create!(number: moves.size + 1, color: color, coordinate: normalize(coordinate))
      update!(status: :finished, result: "Both players passed") if two_passes_in_a_row?
      move
    end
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
