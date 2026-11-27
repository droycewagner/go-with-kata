module Go
  # Fixed handicap placement: black's stones on the star points, in the
  # traditional order (upper right and lower left first). Boards must have
  # an odd size, so there's a center point.
  module Handicap
    COUNTS = (2..9).freeze

    # [x, y] points (0-based, y = 0 at the bottom), or [] for no handicap.
    def self.points(size, count)
      return [] if count.zero?
      raise ArgumentError, "handicap must be 0 or #{COUNTS.min}-#{COUNTS.max}" unless COUNTS.include?(count)

      near = size >= 13 ? 3 : 2 # the 4th line, or the 3rd on small boards
      far = size - 1 - near
      mid = size / 2
      corners = [ [ far, far ], [ near, near ], [ far, near ], [ near, far ] ]
      sides = [ [ near, mid ], [ far, mid ], [ mid, near ], [ mid, far ] ]
      center = [ mid, mid ]

      case count
      when 2..4 then corners.first(count)
      when 5 then [ *corners, center ]
      when 6 then [ *corners, *sides.first(2) ]
      when 7 then [ *corners, *sides.first(2), center ]
      when 8 then [ *corners, *sides ]
      when 9 then [ *corners, *sides, center ]
      end
    end
  end
end
