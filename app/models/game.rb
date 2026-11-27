class Game < ApplicationRecord
  BOARD_SIZES = [ 9, 13, 19 ].freeze
  COMPUTER_PLAYERS = %w[katago claude].freeze
  SCORING_TIMEOUT = 1.minute

  has_many :moves, -> { order(:number) }, dependent: :destroy
  has_many :messages, -> { order(:id) }, dependent: :destroy
  has_many :claude_calls, dependent: :nullify

  enum :status, { playing: "playing", scoring: "scoring", finished: "finished" }, default: :playing

  validates :board_size, inclusion: { in: BOARD_SIZES }
  validates :komi, numericality: true
  validate :komi_is_a_multiple_of_a_half

  broadcasts_refreshes

  scope :most_recently_played_first, -> { order(Arel.sql("COALESCE(last_played_at, created_at) DESC")) }

  def self.move_picker(player)
    case player.to_s
    when "claude" then Claude::MovePicker
    when "katago" then KataGo::MovePicker
    else raise ArgumentError, "unknown computer player #{player.inspect}"
    end
  end

  def board
    moves.reduce(Go::Board.new(board_size)) { |board, move| board.play(move.color, move.coordinate) }
  end

  def next_color
    moves.size.even? ? "black" : "white"
  end

  def last_move
    moves.last
  end

  # KataGo's analysis of the current position. It's saved with the move count
  # it belongs to, so "Ask Claude" and "KataGo's move" on the same position
  # share one search (and KataGo plays the move Claude was shown).
  def katago_analysis(engine: KataGo::Engine.new)
    visits = Rails.configuration.x.katago.max_visits!
    saved = analysis
    if saved && saved["move_number"] == moves.size && saved["visits"] >= visits
      return saved["answer"]
    end

    answer = engine.analyze(self, max_visits: visits)
    update_columns(analysis: { "move_number" => moves.size, "visits" => visits, "answer" => answer })
    answer
  end

  # "Ask KataGo": its top candidates for the player to move, posted to the
  # chat once per position. Uses the saved analysis when it can.
  def post_katago_candidates!(engine: KataGo::Engine.new, limit: 5)
    return katago_candidates_entry if katago_candidates_entry

    color = next_color
    candidates = Array(katago_analysis(engine: engine)["moveInfos"])
      .select { |info| info["move"] && info["winrate"] && info["scoreLead"] }
      .sort_by { |info| info["order"] }.first(limit)
      .map do |info|
        black = color == "black"
        { "move" => info["move"],
          "win_rate" => (black ? info["winrate"] : 1 - info["winrate"]).round(3),
          "score_lead" => (black ? info["scoreLead"] : -info["scoreLead"]).round(1),
          "visits" => info["visits"],
          "line" => Array(info["pv"]).first(6) }
      end

    messages.create!(role: "katago", move_number: moves.size, data: { "color" => color, "candidates" => candidates },
      body: "Top moves for #{color}: #{candidates.map { |c| c["move"] }.join(", ")}")
  rescue ActiveRecord::RecordNotUnique # a simultaneous request posted it first
    messages.reset
    katago_candidates_entry
  end

  # Claude's "Ask Claude" answer for the current position, if any. (When the
  # player can chat, Claude's replies will need telling apart from these.)
  def claude_advice_entry
    messages.find { |message| message.role == "claude" && message.move_number == moves.size }
  end

  # KataGo's candidates already in the chat for the current position, if any.
  def katago_candidates_entry
    messages.find { |message| message.role == "katago" && message.move_number == moves.size }
  end

  # Computer players' move comments and Claude's answers in game order: a
  # move's comment comes before answers given after that move.
  def chat_entries
    commented = moves.select { |move| move.comment.present? }
    (commented + messages.to_a).sort_by do |entry|
      entry.is_a?(Move) ? [ entry.number, 0, entry.created_at ] : [ entry.move_number, 1, entry.created_at ]
    end
  end

  def play!(coordinate, player: "human", comment: nil)
    raise Go::IllegalMove, "the game is over" unless playing?
    raise Go::IllegalMove, "#{thinking_player_name} is still thinking" if thinking? && player != thinking_player

    color = next_color
    coordinate = normalize(coordinate)
    board.play(color, coordinate) # raises Go::IllegalMove

    move = transaction do
      update!(last_played_at: Time.current, move_error: nil)
      moves.create!(number: moves.size + 1, color: color, coordinate: coordinate,
        player: player, comment: comment)
    end
    if two_passes_in_a_row?
      update!(status: :scoring)
      ScoreGameJob.perform_later(self)
    end
    move
  rescue ActiveRecord::RecordNotUnique
    raise Go::IllegalMove, "another move was just played; reload and try again"
  end

  def thinking?
    thinking_since.present? && thinking_player.in?(COMPUTER_PLAYERS) &&
      thinking_since > Game.move_picker(thinking_player).max_duration.ago
  end

  def thinking_player_name
    Move::PLAYER_NAMES[thinking_player]
  end

  def request_move!(player)
    raise ArgumentError, "unknown computer player #{player.inspect}" unless player.in?(COMPUTER_PLAYERS)
    raise Go::IllegalMove, "the game is over" unless playing?
    raise Go::IllegalMove, "#{thinking_player_name} is already thinking" if thinking?
    ClaudeCall.check_rate_limit! if player == "claude"

    claim_turn!(player)
    ComputerMoveJob.perform_later(self, player)
  end

  # "Ask Claude": Claude's read on the position, posted to the chat. Holds
  # the turn lock so the position can't change under the answer.
  def request_advice!
    raise Go::IllegalMove, "the game is over" unless playing?
    raise Go::IllegalMove, "Claude already answered for this position" if claude_advice_entry
    raise Go::IllegalMove, "#{thinking_player_name} is already thinking" if thinking?
    ClaudeCall.check_rate_limit!

    claim_turn!("claude")
    ClaudeAdviceJob.perform_later(self)
  end

  # For games that ended without a score: scoring failed, got stuck, or
  # finished before scoring existed.
  def scoreable?
    score.nil? && (finished? || (scoring? && updated_at < SCORING_TIMEOUT.ago))
  end

  def request_score!
    raise Go::IllegalMove, "the game isn't over" if playing?
    raise Go::IllegalMove, "it's already being counted" unless scoreable?

    # Only succeeds if the game hasn't changed since we loaded it, so two
    # quick clicks can't both start counting.
    claimed = Game.where(id: id, updated_at: updated_at)
      .update_all(status: "scoring", move_error: nil, updated_at: Time.current)
    raise Go::IllegalMove, "it's already being counted" if claimed.zero?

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
    raise Go::IllegalMove, "another player is already thinking" if claimed.zero?

    reload
  end

  def normalize(coordinate)
    return "pass" if coordinate.to_s.strip.casecmp?("pass")
    Go::Coordinate.to_s(Go::Coordinate.parse(coordinate, board_size))
  end

  def komi_is_a_multiple_of_a_half
    errors.add(:komi, "must be a multiple of 0.5") if komi && !(komi * 2).frac.zero?
  end

  def two_passes_in_a_row?
    last_two = moves.last(2)
    last_two.size == 2 && last_two.all?(&:pass?)
  end
end
