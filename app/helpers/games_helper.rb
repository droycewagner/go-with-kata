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

  # What's under way, for the screen-reader status line: a computer's turn
  # or the count.
  def turn_status(game)
    if game.thinking?
      "#{game.thinking_player_name} is thinking…"
    elsif game.scoring? && !game.scoreable?
      "KataGo is counting the score…"
    end
  end

  # Who can be chosen to play a color. The human-like KataGo players are
  # offered only when the human SL model is installed.
  def seat_players(current = nil)
    players = KataGo::MovePicker.human_model? ? Game::SEAT_PLAYERS : %w[human katago]
    players | [ current ].compact
  end

  # [label, player] pairs for the New game form's selects.
  def seat_options
    seat_players.map do |player|
      [ player == "human" ? "You" : "KataGo (#{katago_choice_label(player).downcase_first})", player ]
    end
  end

  # How a KataGo player is described where it's chosen: "Full strength",
  # "Plays like 10k". (Elsewhere it's named, e.g. "KataGo 10k".)
  def katago_choice_label(player)
    rank = player[/\Akatago_(.+)\z/, 1]
    rank ? "Plays like #{rank}" : "Full strength"
  end

  def stone_icon(color, label: color.to_s.capitalize)
    tag.span(class: "stone-icon stone--#{color}", role: "img", aria: { label: label }, title: label)
  end

  # The games list's result, after the winner's stone as in the Game over
  # card: "+1.5", "+R" (resignation), or "Draw".
  def short_result(game)
    winner = game.winner
    if winner
      { text: "+#{game.resigned_by ? "R" : format_points(game.winning_margin)}", winner: winner }
    elsif game.score
      { text: "Draw", winner: nil }
    else
      { text: game.playing? ? "playing" : game.scoring? ? "counting" : "unscored", winner: nil }
    end
  end

  COORDINATE = /\b[A-HJ-T](?:1[0-9]|[1-9])\b/

  # A model's text (Claude's answers and move comments) as paragraphs of
  # plain text. Escaped rather than sanitized: the sanitizer would read
  # "x<y" as the start of a tag and drop the rest of the line.
  def plain_text(text)
    simple_format(ERB::Util.html_escape(text))
  end

  # Claude's answer as paragraphs, with each of KataGo's suggested moves it
  # mentions as a button that plays it, while the position is unchanged.
  # While a turn is under way (including Claude writing this answer) the
  # buttons show but are disabled, so they don't pop in when it ends.
  def message_body_with_moves(message, game)
    moves = message.current? && game.human_to_play? ? message.katago_moves : []
    return plain_text(message.body) if moves.empty?

    color = message.data["color"]
    html = message.body.split(/(#{COORDINATE})/o).map do |piece|
      next ERB::Util.html_escape(piece) unless moves.include?(piece)

      button_to game_moves_path(game), params: { coordinate: piece }, disabled: game.thinking?,
        data: { board_preview: piece },
        class: "inline-move outline", title: "Play #{piece} for #{color}" do
        safe_join([ piece, " ", stone_icon(color) ])
      end
    end.join

    # Safe: every piece of Claude's text was escaped above. Paragraphs are
    # divs because a <p> can't contain the buttons' forms (the browser would
    # close it at the first one).
    simple_format(html.html_safe, {}, sanitize: false, wrapper_tag: "div")
  end

  # A playback button: a link to the position after `move` (none for the
  # live game), or a disabled button when there's nowhere to go.
  def playback_step(game, name, label, move, enabled:)
    options = { class: "secondary outline", title: label, aria: { label: label } }
    return tag.button(icon(name), type: "button", disabled: true, **options) unless enabled

    link_to icon(name), game_path(game, move: (move unless move == game.moves.size)),
      role: "button", data: { turbo_action: "replace", playback_target: name }, **options
  end

  # A score lead from the mover's point of view: "+1.2", "−0.5", "0".
  def format_lead(lead)
    return "0" if lead.zero?

    "#{lead.positive? ? "+" : "−"}#{format_points(lead.abs)}"
  end

  def format_points(number) = Go::Score.format_points(number)
end
