module Crosscheck
  # Random games for comparing our rules and scoring with reference
  # implementations. Players choose random legal moves but never fill their
  # own one-point eyes, so games end (two passes) in settled-looking positions
  # with captures, kos, and the occasional seki along the way.
  class RandomGames
    Game = Struct.new(:size, :moves, :board, keyword_init: true)

    def initialize(seed:)
      @random = Random.new(seed)
    end

    def play(size, max_moves: size * size * 3)
      board = Go::Board.new(size)
      moves = []
      color = :black

      until moves.last(2).count { |_, c| c == "pass" } == 2 || moves.size >= max_moves
        coordinate = nil
        shuffled_points(size).each do |point|
          next unless board.empty?(point)
          next if own_eye?(board, point, color)

          begin
            board = board.play(color, point)
            coordinate = Go::Coordinate.to_s(point)
            break
          rescue Go::IllegalMove
            next
          end
        end

        if coordinate.nil?
          board = board.pass
          coordinate = "pass"
        end
        moves << [ color, coordinate ]
        color = color == :black ? :white : :black
      end

      Game.new(size: size, moves: moves, board: board)
    end

    # Each living-looking group is marked dead with the given probability, to
    # exercise scoring with dead stones in all sorts of places.
    def mark_dead(board, probability)
      dead = Set.new
      seen = Set.new
      board.size.times do |x|
        board.size.times do |y|
          next if seen.include?([ x, y ]) || board.empty?([ x, y ])

          group = group_at(board, [ x, y ])
          seen.merge(group)
          dead.merge(group) if @random.rand < probability
        end
      end
      dead
    end

    private

    def shuffled_points(size)
      (0...size).to_a.product((0...size).to_a).shuffle(random: @random)
    end

    def own_eye?(board, (x, y), color)
      [ [ x + 1, y ], [ x - 1, y ], [ x, y + 1 ], [ x, y - 1 ] ]
        .select { |n| Go::Coordinate.on_board?(n, board.size) }
        .all? { |n| board.at(n) == color }
    end

    def group_at(board, start)
      color = board.at(start)
      group = Set[start]
      frontier = [ start ]
      while (x, y = frontier.pop)
        [ [ x + 1, y ], [ x - 1, y ], [ x, y + 1 ], [ x, y - 1 ] ].each do |n|
          next unless Go::Coordinate.on_board?(n, board.size) && board.at(n) == color && !group.include?(n)

          group << n
          frontier << n
        end
      end
      group
    end
  end
end
