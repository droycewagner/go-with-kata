# A game as SGF (Smart Game Format, FF[4]), the file other Go programs open.
# KataGo's evaluations and the chat become comments on the move they follow.
class Sgf
  def initialize(game)
    @game = game
  end

  def filename = "game-#{@game.id}.sgf"

  def to_s
    "(#{root}#{@game.moves.map { |move| move_node(move) }.join})\n"
  end

  private

  def root
    properties = {
      "FF" => 4, "GM" => 1, "CA" => "UTF-8", "AP" => ApplicationHelper::APP_NAME,
      "GN" => "Game #{@game.id}", "DT" => @game.created_at.to_date.iso8601,
      "SZ" => @game.board_size, "KM" => Go::Score.format_points(@game.komi), "RU" => "Japanese",
      "PB" => Move::PLAYER_NAMES.fetch(@game.black_player), "PW" => Move::PLAYER_NAMES.fetch(@game.white_player),
      "RE" => result, "HA" => (@game.handicap if @game.handicap.positive?)
    }.compact
    handicap = @game.handicap_stones.map { |coordinate| "[#{point(coordinate)}]" }.join

    ";#{properties.map { |name, value| property(name, value) }.join}#{"AB#{handicap}" if handicap.present?}#{comment(0)}"
  end

  def move_node(move)
    ";#{move.color == "black" ? "B" : "W"}[#{point(move.coordinate) unless move.pass?}]#{comment(move.number, move)}"
  end

  # SGF points are two letters, column then row, from the top-left corner
  # ("aa"); GTP rows count from the bottom.
  def point(coordinate)
    x, y = Go::Coordinate.parse(coordinate, @game.board_size)
    [ x, @game.board_size - 1 - y ].map { |n| (97 + n).chr }.join
  end

  # SGF's results: "B+R", "W+2.5", "0" for a draw; none if never decided.
  def result
    if (winner = @game.winner)
      "#{winner[0].upcase}+#{@game.resigned_by ? "R" : Go::Score.format_points(@game.winning_margin)}"
    elsif @game.score
      "0"
    end
  end

  def comment(move_number, move = nil)
    lines = []
    if move
      lines << "#{move.player_name}: #{move.comment}" if move.comment.present?
      lines << evaluation(move) if move.standing
    end
    messages.fetch(move_number, []).each { |message| lines << "#{message.author_name}: #{message.body}" }
    property("C", lines.join("\n\n")) if lines.any?
  end

  def evaluation(move)
    standing = move.standing
    return "KataGo: even" unless standing[:color]

    "KataGo: #{standing[:color][0].upcase}+#{Go::Score.format_points(standing[:lead].round(1))}, #{(standing[:win_rate] * 100).round}%"
  end

  def messages
    @messages ||= @game.messages.group_by(&:move_number)
  end

  # In SGF text, "]" ends the value and "\" escapes.
  def property(name, value)
    "#{name}[#{value.to_s.gsub(/[\\\]]/) { "\\#{it}" }}]"
  end
end
