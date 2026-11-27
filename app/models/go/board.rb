module Go
  # An immutable position. Enforces captures, no suicide, and simple ko: a move
  # may not recreate the position from before the opponent's last move.
  class Board
    COLORS = %i[black white].freeze
    SYMBOLS = { black: "X", white: "O", nil => "." }.freeze

    attr_reader :size, :captures

    # stones: { [x, y] => :black | :white }
    def initialize(size, stones: {}, previous: nil, captures: { black: 0, white: 0 })
      @size = size
      @stones = stones.freeze
      @previous = previous
      @captures = captures.freeze
    end

    def at(coordinate)
      @stones[point(coordinate)]
    end

    def empty?(coordinate)
      at(coordinate).nil?
    end

    def play(color, coordinate)
      color = color.to_sym
      raise ArgumentError, "unknown color #{color.inspect}" unless COLORS.include?(color)
      return pass if coordinate.to_s.casecmp?("pass")

      move = point(coordinate)
      raise IllegalMove, "#{Coordinate.to_s(move)} is occupied" if @stones.key?(move)

      stones = @stones.merge(move => color)

      captured = neighbors(move)
        .select { |n| stones[n] == opponent(color) }
        .map { |n| group_at(stones, n) }
        .select { |group| liberties(stones, group).empty? }
        .reduce(Set.new, :|)
      captured.each { |p| stones.delete(p) }

      if liberties(stones, group_at(stones, move)).empty?
        raise IllegalMove, "#{Coordinate.to_s(move)} would be suicide"
      end
      if stones == @previous
        raise IllegalMove, "#{Coordinate.to_s(move)} retakes a ko too soon"
      end

      Board.new(size,
        stones: stones,
        previous: @stones,
        captures: @captures.merge(color => @captures[color] + captured.size))
    end

    # Changes no stones, but lifts any ko restriction.
    def pass
      Board.new(size, stones: @stones, previous: @stones, captures: @captures)
    end

    # Top row first.
    def rows
      (size - 1).downto(0).map do |y|
        (0...size).map { |x| @stones[[ x, y ]] }
      end
    end

    def to_s
      rows.map { |row| row.map { |stone| SYMBOLS[stone] }.join(" ") }.join("\n")
    end

    private

    def point(coordinate)
      coordinate.is_a?(Array) ? coordinate : Coordinate.parse(coordinate, size)
    end

    def opponent(color)
      color == :black ? :white : :black
    end

    def neighbors(point)
      x, y = point
      [ [ x + 1, y ], [ x - 1, y ], [ x, y + 1 ], [ x, y - 1 ] ]
        .select { |n| Coordinate.on_board?(n, size) }
    end

    def group_at(stones, start)
      color = stones[start]
      group = Set[start]
      frontier = [ start ]
      while (current = frontier.pop)
        neighbors(current).each do |n|
          next unless stones[n] == color && !group.include?(n)
          group << n
          frontier << n
        end
      end
      group
    end

    def liberties(stones, group)
      group.flat_map { |p| neighbors(p) }.reject { |n| stones.key?(n) }.to_set
    end
  end
end
