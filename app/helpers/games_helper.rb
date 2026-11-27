module GamesHelper
  STAR_POINTS = {
    9 => %w[C3 G3 E5 C7 G7],
    13 => %w[D4 K4 G7 D10 K10],
    19 => %w[D4 K4 Q4 D10 K10 Q10 D16 K16 Q16]
  }.freeze

  def point_classes(x, y, size)
    classes = [ "point" ]
    classes << "edge-left" if x == 0
    classes << "edge-right" if x == size - 1
    classes << "edge-bottom" if y == 0
    classes << "edge-top" if y == size - 1
    classes << "star" if STAR_POINTS.fetch(size).include?(Go::Coordinate.to_s([ x, y ]))
    classes.join(" ")
  end

  # { "C7" => "black", ... } for a scored game, otherwise empty.
  def territory_owners(game)
    return {} unless game.score

    game.score["territory"].flat_map { |owner, coordinates| coordinates.map { |c| [ c, owner ] } }.to_h
  end

  def format_points(number)
    number % 1 == 0 ? number.to_i.to_s : number.to_s
  end
end
