module Go
  # GTP coordinates: "A1" is [0, 0], the bottom-left corner. Columns skip "I".
  module Coordinate
    LETTERS = (("A".."Z").to_a - [ "I" ]).freeze

    module_function

    def parse(string, size)
      match = string.to_s.strip.upcase.match(/\A([A-Z])(\d{1,2})\z/)
      raise IllegalMove, "#{string.inspect} is not a coordinate" unless match

      point = [ LETTERS.index(match[1]), match[2].to_i - 1 ]
      raise IllegalMove, "#{string} is off the board" unless point[0] && on_board?(point, size)

      point
    end

    def to_s(point)
      x, y = point
      "#{LETTERS.fetch(x)}#{y + 1}"
    end

    def on_board?(point, size)
      point.all? { |n| n.between?(0, size - 1) }
    end
  end
end
