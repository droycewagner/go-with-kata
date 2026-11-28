module Claude
  # Claude's answers in the game's chat: a reply to the player's message, or
  # its read on the position ("Ask Claude"). Either way Claude sees the
  # current position and the conversation so far, and the answer streams into
  # the page as Claude writes it.
  class Chat
    # How often open pages get the answer so far.
    STREAM_INTERVAL = 0.2

    # The longest an answer can legitimately take (one Claude call, plus
    # KataGo's analysis and starting the CLI), after which its lock expires.
    def self.max_duration = Rails.configuration.x.claude.timeout! + 30.seconds

    RULES = "Columns are letters from the left, skipping I; rows are numbers with 1 at the bottom."
    # The chat shows answers as plain text, so Markdown would show as is.
    PLAIN_TEXT = "Write plain sentences: no Markdown, so no bold, headings, or bullet lists."

    CHAT_PROMPT = <<~TEXT.squish
      You are talking about a game of Go with the player, in a chat beside the
      board. #{RULES} Answer the player's latest message directly. When it's
      about the position, be concrete: name groups, weaknesses, and moves with
      coordinates, and say how play might continue. The player wants to learn,
      so explain the reasoning: why a move works, what it threatens, and what
      goes wrong otherwise. Don't characterize how the game is going or offer
      encouragement unless asked. Cite KataGo's numbers only when they bear on
      a point. #{PLAIN_TEXT} Take the room the question needs, in short
      paragraphs.
    TEXT

    ADVICE_PROMPT = <<~TEXT.squish
      You are analyzing a game of Go alongside the player. #{RULES} Write like
      a strong player's analysis notes: name the groups, weaknesses, and
      candidate moves that matter now, with coordinates, and say what each
      move does and how play might continue. Don't characterize how the game
      is going (no "a tough spot" or "well ahead"), and don't give general
      advice or encouragement; state the specifics and the reasoning. Cite
      KataGo's numbers only when they bear on a point. #{PLAIN_TEXT} A few
      short paragraphs; explain the reasoning behind each point, since the
      player wants to learn from it.
    TEXT

    def initialize(game, cli: Cli.new, engine: KataGo::Engine.new)
      @game = game
      @cli = cli
      @engine = engine
    end

    def reply_to!(message)
      existing = @game.messages.find { |m| m.data&.dig("reply_to") == message.id }
      return existing if existing # never pay for a duplicate

      answer!(system_prompt: CHAT_PROMPT, purpose: "chat", data: { "kind" => "chat", "reply_to" => message.id }) do |position|
        <<~TEXT
          #{Conversation.new(@game, before: message)}#{position}
          It's #{position.color}'s turn.#{player_note} The player writes:
          #{message.body}
        TEXT
      end
    end

    # "Ask Claude": once per position.
    def advise!
      return @game.claude_advice_entry if @game.claude_advice_entry # never pay for a duplicate

      answer!(system_prompt: ADVICE_PROMPT, purpose: "advice", data: { "kind" => "advice" }) do |position|
        <<~TEXT
          #{Conversation.new(@game)}#{position}
          It's #{position.color}'s turn. The player to move asks for your read on the position.
        TEXT
      end
    end

    private

    # Posts Claude's answer to the prompt the block builds from the position.
    # The message is created at the first text (which touches the game, so
    # open pages refresh and show it), then updated in place as more arrives.
    def answer!(system_prompt:, purpose:, data:)
      position = Position.with_analysis(@game, engine: @engine)
      data = data.merge("color" => position.color, "katago_moves" => position.katago_moves)
      reply = nil
      shown_at = nil

      text = @cli.stream(yield(position), system_prompt: system_prompt, purpose: purpose, game: @game) do |so_far|
        next if so_far.blank?

        if reply.nil?
          reply = @game.messages.create!(role: "claude", body: clean(so_far), move_number: @game.moves.size, data: data)
        elsif shown_at.nil? || monotonic_now - shown_at >= STREAM_INTERVAL
          reply.update_columns(body: clean(so_far)) # no touch, so no full-page refresh
          reply.broadcast_body
          shown_at = monotonic_now
        end
      end
      raise Failed, "its answer was empty" if text.blank?

      reply ||= @game.messages.build(role: "claude", move_number: @game.moves.size, data: data)
      reply.update!(body: clean(text))
      reply
    rescue StandardError
      reply&.destroy # don't leave half an answer in the chat
      raise
    end

    def clean(text) = text.strip.truncate(Message::MAX_LENGTH)

    def monotonic_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    def player_note
      humans = %w[black white].select { |color| @game.player_for(color) == "human" }
      " The player is #{humans.first}." if humans.one?
    end
  end
end
