class Game < ApplicationRecord
  # Something the game doesn't allow right now (it's over, someone else is
  # thinking), as opposed to Go::IllegalMove, a move the rules forbid.
  class NotAllowed < StandardError; end

  BOARD_SIZES = [ 9, 13, 19 ].freeze
  KATAGO_PLAYERS = KataGo::MovePicker.players.freeze
  SEAT_PLAYERS = [ "human", *KATAGO_PLAYERS ].freeze
  # Who may hold the turn lock: a KataGo making a move, or Claude answering.
  TURN_HOLDERS = [ *KATAGO_PLAYERS, "claude" ].freeze
  SCORING_TIMEOUT = 1.minute
  # Between automatic computer moves, so a KataGo-vs-KataGo game can be followed.
  AUTOPLAY_PAUSE = 1.5.seconds

  has_many :moves, -> { order(:number) }, dependent: :destroy
  has_many :messages, -> { order(:id) }, dependent: :destroy
  has_many :claude_calls, dependent: :nullify

  enum :status, { playing: "playing", scoring: "scoring", finished: "finished" }, default: :playing

  validates :board_size, inclusion: { in: BOARD_SIZES }
  validates :handicap, inclusion: { in: [ 0, *Go::Handicap::COUNTS ] }
  validates :black_player, :white_player, inclusion: { in: SEAT_PLAYERS }
  validates :komi, numericality: { in: -400..400 } # KataGo's limits
  validate :komi_is_a_multiple_of_a_half
  validate :players_fixed_once_over, on: :update
  validate :human_like_players_need_the_model

  broadcasts_refreshes

  scope :most_recently_played_first, -> { order(Arel.sql("COALESCE(last_played_at, created_at) DESC")) }

  # How long a turn may hold the lock before it's treated as dead (e.g. the
  # server stopped mid-turn).
  def self.max_turn_duration(holder)
    holder == "claude" ? Claude::Chat.max_duration : KataGo::MovePicker.max_duration
  end

  # A new game's form starts with KataGo as white, and komi blank so it
  # defaults to suit the handicap (see default_komi).
  def self.with_defaults
    new(white_player: "katago", komi: nil)
  end

  # Half a point breaks ties; with a handicap, the stones replace komi.
  def self.default_komi(handicap)
    handicap.to_i.zero? ? 6.5 : 0.5
  end

  def board
    board_after(moves.size)
  end

  # The position after the first `count` moves (0 is the starting position).
  def board_after(count)
    moves.first(count).reduce(starting_board) { |board, move| board.play(move.color, move.coordinate) }
  end

  def handicap_stones
    Go::Handicap.points(board_size, handicap).map { |point| Go::Coordinate.to_s(point) }
  end

  # White moves first in a handicap game.
  def first_color
    handicap.zero? ? "black" : "white"
  end

  def color_of_move(number)
    number.odd? ? first_color : opposite(first_color)
  end

  def next_color
    color_of_move(moves.size + 1)
  end

  def last_move
    moves.last
  end

  # KataGo's analysis of the current position. It's saved with the move count
  # it belongs to, so "Ask Claude" and "KataGo's move" on the same position
  # share one search (and KataGo plays the move Claude was shown). A saved
  # search with at least the visits asked for will do: KataGo's move (fewer
  # visits) reuses the analysis's search, not the other way round.
  def katago_analysis(engine: KataGo::Engine.new, visits: analysis_visits)
    saved = analysis
    if saved && saved["move_number"] == moves.size && saved["visits"] >= visits
      return saved["answer"]
    end

    answer = engine.analyze(self, max_visits: visits)
    update_columns(analysis: { "move_number" => moves.size, "visits" => visits, "answer" => answer })
    answer
  end

  # Visits for the analysis shown to the player and Claude (more on big
  # boards, where 100 spread too thin across the candidates).
  def analysis_visits
    Rails.configuration.x.katago.analysis_visits!.fetch(board_size)
  end

  # "Ask KataGo": its top candidates for the player to move, posted to the
  # chat once per position. Uses the saved analysis when it can.
  def post_katago_candidates!(engine: KataGo::Engine.new, limit: 5)
    raise NotAllowed, "the game is over" unless playing?
    return katago_candidates_entry if katago_candidates_entry

    color = next_color
    candidates = KataGo::Candidates.top(katago_analysis(engine: engine), color: color, limit: limit)

    messages.create!(role: "katago", move_number: moves.size, data: { "color" => color, "candidates" => candidates },
      body: "Top moves for #{color}: #{candidates.map { |c| c["move"] }.join(", ")}")
  rescue ActiveRecord::RecordNotUnique # a simultaneous request posted it first
    messages.reset
    katago_candidates_entry
  end

  # Claude's "Ask Claude" answer for the current position, if any.
  def claude_advice_entry
    messages.find { |message| message.advice? && message.move_number == moves.size }
  end

  # KataGo's candidates already in the chat for the current position, if any.
  def katago_candidates_entry
    messages.find { |message| message.role == "katago" && message.move_number == moves.size }
  end

  # Computer moves and messages in game order: a move comes before answers
  # given after it. (The human's own moves are on the board.)
  def chat_entries
    computer_moves = moves.reject { |move| move.player == "human" }
    (computer_moves + messages.to_a).sort_by do |entry|
      entry.is_a?(Move) ? [ entry.number, 0, entry.created_at ] : [ entry.move_number, 1, entry.created_at ]
    end
  end

  # number: the move number KataGo chose the move for, so a move chosen for
  # one position is never played on another.
  def play!(coordinate, player: "human", evaluation: nil, number: nil)
    coordinate = normalize(coordinate)

    # with_lock reloads the game inside a write transaction (SQLite's are
    # IMMEDIATE), so the checks see the latest state: a resignation or another
    # move from a request or job that loaded the game earlier.
    move = with_lock do
      raise NotAllowed, "the game is over" unless playing?
      raise NotAllowed, "#{thinking_player_name} is still thinking" if thinking? && player != thinking_player
      raise NotAllowed, "it's #{Move::PLAYER_NAMES[player_for(next_color)]}'s turn" if player == "human" && !human_to_play?
      raise NotAllowed, "the position changed meanwhile" if number && number != moves.size + 1

      color = next_color
      board.play(color, coordinate) # raises Go::IllegalMove

      update!(last_played_at: Time.current, move_error: nil)
      created = moves.create!(number: moves.size + 1, color: color, coordinate: coordinate,
        player: player, evaluation: evaluation)
      update!(status: :scoring, scoring_since: Time.current) if two_passes_in_a_row?
      created
    end
    ScoreGameJob.perform_later(self) if scoring?
    move
  rescue ActiveRecord::RecordNotUnique
    raise NotAllowed, "another move was just played; reload and try again"
  end

  def thinking?
    thinking_since.present? && thinking_player.in?(TURN_HOLDERS) &&
      thinking_since > Game.max_turn_duration(thinking_player).ago
  end

  # When the current wait (a computer's turn, or counting) times out, if
  # we're waiting. Nothing is written then, so nothing is broadcast: the page
  # refreshes itself at this time (the refresh Stimulus controller).
  def wait_ends_at
    if thinking?
      thinking_since + Game.max_turn_duration(thinking_player)
    elsif scoring? && !scoreable?
      scoring_since + SCORING_TIMEOUT
    end
  end

  def thinking_player_name = Move::PLAYER_NAMES[thinking_player]

  def request_move!(player, wait: 0.seconds)
    raise ArgumentError, "unknown KataGo player #{player.inspect}" unless player.in?(KATAGO_PLAYERS)
    raise NotAllowed, "the game is over" unless playing?
    raise NotAllowed, "#{thinking_player_name} is already thinking" if thinking?

    claim_turn!(player)
    ComputerMoveJob.set(wait: wait).perform_later(self, player)
  end

  def player_for(color)
    color == "black" ? black_player : white_player
  end

  # Who "KataGo's move" plays as: the KataGo seated at the color to move
  # (it restarts a stalled KataGo turn), or full-strength KataGo for a human.
  def katago_to_move
    player_for(next_color).presence_in(KATAGO_PLAYERS) || "katago"
  end

  def human_to_play?
    player_for(next_color) == "human"
  end

  # Starts KataGo's turn if it plays the color to move. Call it after a move
  # or a change of players; it does nothing if a turn is already running.
  def continue!
    # The caller's copy may predate a seat change or a released turn lock
    # from another request or job; decide on the current state.
    reload
    player = player_for(next_color)
    return unless playing? && player.in?(KATAGO_PLAYERS) && !thinking?

    # Japanese rules use simple ko, so two KataGos could repeat a triple ko
    # forever; a normal game is far shorter than this.
    if moves.size >= 2 * board_size**2
      return update!(move_error: "KataGo stopped playing automatically after #{moves.size} moves")
    end

    # Pause only between two KataGo seats' moves; a human (or a move played
    # for a human's color with "KataGo's move") gets an answer at once.
    autoplay = last_move && player_for(last_move.color).in?(KATAGO_PLAYERS)
    request_move!(player, wait: autoplay ? AUTOPLAY_PAUSE : 0.seconds)
  rescue NotAllowed # another turn started meanwhile
    nil
  end

  # "Ask Claude": Claude's read on the position, posted to the chat. Holds
  # the turn lock so the position can't change under the answer.
  def request_advice!
    raise NotAllowed, "the game is over" unless playing?
    raise NotAllowed, "Claude already answered for this position" if claude_advice_entry
    raise NotAllowed, "#{thinking_player_name} is already thinking" if thinking?
    ClaudeCall.check_rate_limit!

    claim_turn!("claude")
    ClaudeReplyJob.perform_later(self)
  end

  # The player's chat: posts their message and has Claude reply. Holds the
  # turn lock like Ask Claude.
  def chat!(body)
    raise NotAllowed, "the game is over" unless playing?
    raise NotAllowed, "#{thinking_player_name} is already thinking" if thinking?
    # Not messages.build: a rejected message would stay in the association
    # and fail the game's next save.
    message = Message.new(game: self, role: "user", body: body.to_s.strip, move_number: moves.size)
    message.validate!
    ClaudeCall.check_rate_limit!

    claim_turn!("claude")
    message.save!
    ClaudeReplyJob.perform_later(self, message)
    message
  end

  # The winning color once there's a result: by resignation or by the
  # count. Nil while playing, for a draw, or when the game wasn't counted.
  def winner
    return opposite(resigned_by) if resigned_by
    return unless score

    margin = score["black"]["total"] - score["white"]["total"]
    ("black" if margin.positive?) || ("white" if margin.negative?)
  end

  # Points the winner won by (nil for a resignation or an uncounted game).
  def winning_margin
    (score["black"]["total"] - score["white"]["total"]).abs if score
  end

  # The human player's color; with two humans, the one to move.
  def resigning_color
    humans = %w[black white].select { |color| player_for(color) == "human" }
    humans.one? ? humans.first : (next_color if humans.any?)
  end

  def resign!
    with_lock do # see play!
      raise NotAllowed, "the game is over" unless playing?
      raise NotAllowed, "#{thinking_player_name} is still thinking" if thinking?
      color = resigning_color or raise NotAllowed, "only KataGo is playing"

      update!(status: :finished, resigned_by: color, result: "#{opposite(color).capitalize} wins by resignation")
    end
  end

  # For games that ended without a score: scoring failed, got stuck, or
  # finished before scoring existed. (A resignation needs no score.)
  def scoreable?
    score.nil? && resigned_by.nil? && (finished? || (scoring? && (scoring_since.nil? || scoring_since < SCORING_TIMEOUT.ago)))
  end

  def request_score!
    raise NotAllowed, "the game isn't over" if playing?
    raise NotAllowed, "it's already being counted" unless scoreable?

    # Only succeeds if nobody started or finished counting since we loaded
    # the game, so two quick clicks can't both start, and a count that just
    # finished isn't redone.
    claimed = Game.where(id: id, scoring_since: scoring_since, score: nil)
      .update_all(status: "scoring", scoring_since: Time.current, move_error: nil, updated_at: Time.current)
    raise NotAllowed, "it's already being counted" if claimed.zero?

    reload
    ScoreGameJob.perform_later(self)
  end

  # Only while still scoring, so a duplicate scoring job can't undo a result.
  def scoring_failed!(message)
    with_lock do
      update!(status: :finished, result: "Both players passed", move_error: message) if scoring?
    end
  end

  # Releases the lock only if it's still the one this turn claimed: a job
  # whose lock expired must not unlock a newer turn.
  def finish_turn!(error: nil, action: "move")
    message = "#{thinking_player_name} couldn't #{action}: #{error}" if error
    released = Game.where(id: id, thinking_since: thinking_since)
      .update_all(thinking_since: nil, thinking_player: nil, move_error: message, updated_at: Time.current)
    reload
    broadcast_refresh_later if released.positive?
  end

  private

  # Only succeeds if nobody else claimed the turn since we loaded this game,
  # so two quick clicks can't both start one.
  def claim_turn!(player)
    claimed = Game.where(id: id, status: "playing", thinking_since: thinking_since)
      .update_all(thinking_since: Time.current, thinking_player: player, move_error: nil, updated_at: Time.current)
    raise NotAllowed, "another player is already thinking" if claimed.zero?

    reload
  end

  def starting_board
    Go::Board.new(board_size, stones: Go::Handicap.points(board_size, handicap).to_h { |point| [ point, :black ] })
  end

  def opposite(color)
    color == "black" ? "white" : "black"
  end

  def normalize(coordinate)
    return "pass" if coordinate.to_s.strip.casecmp?("pass")
    Go::Coordinate.to_s(Go::Coordinate.parse(coordinate, board_size))
  end

  # The finished scoreboard shows who played each color.
  def players_fixed_once_over
    return if playing? || !(black_player_changed? || white_player_changed?)

    errors.add(:base, "Players can't change once the game is over")
  end

  # Without the human SL model KataGo can't play them (the menus don't offer
  # them then); games that already have one keep it.
  def human_like_players_need_the_model
    return if KataGo::MovePicker.human_model?

    %w[black white].each do |color|
      next unless attribute_changed?("#{color}_player") && player_for(color).in?(KATAGO_PLAYERS - [ "katago" ])

      errors.add(:"#{color}_player", "needs KataGo's human model (see KATAGO_HUMAN_MODEL)")
    end
  end

  def komi_is_a_multiple_of_a_half
    errors.add(:komi, "must be a multiple of 0.5") if komi && !(komi * 2).frac.zero?
  end

  def two_passes_in_a_row?
    last_two = moves.last(2)
    last_two.size == 2 && last_two.all?(&:pass?)
  end
end
