module Go
  # Japanese (territory) counting. `ownership` maps each [x, y] to a value from
  # -1 (white's) to 1 (black's), e.g. KataGo's estimate. A stone on a point
  # the other side clearly owns is dead; points near 0 (seki, dame) are neutral.
  class Score
    THRESHOLD = 0.5

    attr_reader :dead_stones, :territory

    def initialize(board, ownership, komi:)
      @board = board
      @komi = komi.to_d
      @dead_stones = { black: [], white: [] }
      @territory = { black: [], white: [] }

      ownership.each do |point, value|
        owner = owner(value) or next
        stone = board.at(point)
        @dead_stones[stone] << point if stone && stone != owner
        @territory[owner] << point if stone.nil? || stone != owner
      end
    end

    def prisoners(color)
      @board.captures[color] + @dead_stones[opponent(color)].size
    end

    def total(color)
      @territory[color].size + prisoners(color) + (color == :white ? @komi : 0)
    end

    def result
      margin = total(:black) - total(:white)
      return "Draw" if margin.zero?

      "#{margin.positive? ? "Black" : "White"} wins by #{format_points(margin.abs)}"
    end

    def to_h
      {
        result: result,
        komi: @komi.to_f,
        black: { territory: @territory[:black].size, prisoners: prisoners(:black), total: total(:black).to_f },
        white: { territory: @territory[:white].size, prisoners: prisoners(:white), total: total(:white).to_f },
        dead_stones: coordinates(@dead_stones.values.flatten(1)),
        territory: { black: coordinates(@territory[:black]), white: coordinates(@territory[:white]) }
      }
    end

    private

    def owner(value)
      if value >= THRESHOLD then :black
      elsif value <= -THRESHOLD then :white
      end
    end

    def opponent(color)
      color == :black ? :white : :black
    end

    def coordinates(points)
      points.map { |p| Coordinate.to_s(p) }.sort
    end

    def format_points(n)
      n == n.to_i ? n.to_i.to_s : n.to_f.to_s
    end
  end
end
