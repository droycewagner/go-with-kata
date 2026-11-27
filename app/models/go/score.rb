module Go
  # Japanese (territory) counting once the dead stones are known. Territory
  # comes from Go::TerritoryScoring, which handles seki (no territory) and
  # false eyes (must be filled, so not territory). Dead stones are prisoners
  # and the points under them are territory.
  class Score
    COLORS = { TerritoryScoring::BLACK => :black, TerritoryScoring::WHITE => :white }.freeze

    attr_reader :dead_stones, :territory

    # dead_stones: [x, y] points; points without a stone are ignored.
    def initialize(board, dead_stones:, komi:)
      @board = board
      @komi = komi.to_d
      @dead_stones = { black: [], white: [] }
      dead_stones.each do |point|
        stone = board.at(point)
        @dead_stones[stone] << point if stone
      end

      @territory = { black: [], white: [] }
      dead = @dead_stones.values.flatten(1).to_set
      TerritoryScoring.call(stones_grid, dead_grid(dead)).each_with_index do |row, i|
        row.each_with_index do |loc, x|
          owner = COLORS[loc.is_territory_for]
          @territory[owner] << [ x, board.size - 1 - i ] if owner
        end
      end
    end

    def prisoners(color)
      @board.captures[color] + @dead_stones[opponent(color)].size
    end

    def total(color)
      @territory[color].size + prisoners(color) + (color == :white ? @komi : 0)
    end

    # Whole numbers without a decimal: 6.5 → "6.5", 3.0 → "3".
    def self.format_points(n)
      n == n.to_i ? n.to_i.to_s : n.to_f.to_s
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

    # Grids for TerritoryScoring: [y][x] with the top row first.
    def stones_grid
      value = { black: TerritoryScoring::BLACK, white: TerritoryScoring::WHITE, nil => TerritoryScoring::EMPTY }
      @board.rows.map { |row| row.map { |stone| value.fetch(stone) } }
    end

    def dead_grid(dead)
      Array.new(@board.size) do |i|
        Array.new(@board.size) { |x| dead.include?([ x, @board.size - 1 - i ]) }
      end
    end

    def opponent(color)
      color == :black ? :white : :black
    end

    def coordinates(points)
      points.map { |p| Coordinate.to_s(p) }.sort
    end

    def format_points(n) = self.class.format_points(n)
  end
end
