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

  # The color that played move `number` (black plays the odd moves).
  def move_color(number)
    number.odd? ? :black : :white
  end

  def stone_icon(color, label: color.to_s.capitalize)
    tag.span(class: "stone-icon stone--#{color}", role: "img", aria: { label: label }, title: label)
  end

  # Standard Go notation for the games list: "B+1.5", "W+8", "Draw".
  def short_result(game)
    score = game.score
    return { text: game.playing? ? "playing" : game.scoring? ? "counting" : "unscored", winner: nil } unless score

    margin = score["black"]["total"] - score["white"]["total"]
    return { text: "Draw", winner: nil } if margin.zero?

    winner = margin.positive? ? "black" : "white"
    { text: "#{winner[0].upcase}+#{format_points(margin.abs)}", winner: winner }
  end

  def format_points(number)
    number % 1 == 0 ? number.to_i.to_s : number.to_s
  end
end
