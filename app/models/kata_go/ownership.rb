module KataGo
  # KataGo's ownership estimate: for each point, who it expects to own it at
  # the end, from -1 (white's) to 1 (black's). Scoring uses it to find dead
  # stones; Claude's prompt shows it as a diagram.
  module Ownership
    # A stone is dead if KataGo is at least this sure the other side owns its
    # point.
    DEAD_THRESHOLD = 0.5

    module_function

    # { [x, y] => value }. KataGo lists ownership row by row, starting at the
    # top-left corner.
    def by_point(values, size)
      values.each_with_index.to_h { |value, i| [ [ i % size, size - 1 - i / size ], value ] }
    end

    # The [x, y] points of stones on points the other side owns.
    def dead_stones(board, ownership)
      ownership.select do |point, value|
        case board.at(point)
        when :black then value <= -DEAD_THRESHOLD
        when :white then value >= DEAD_THRESHOLD
        end
      end.keys
    end
  end
end
