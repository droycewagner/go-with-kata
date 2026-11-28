module Claude
  # The player's chat: Claude answers a message the player wrote, seeing the
  # current position and the conversation so far. The reply streams into the
  # page as Claude writes it.
  class Chat
    MAX_LENGTH = 2000
    # How often open pages get the reply so far.
    STREAM_INTERVAL = 0.2

    # One Claude call, like Ask Claude's.
    def self.max_duration = Advisor.max_duration

    SYSTEM_PROMPT = <<~TEXT.squish
      You are talking about a game of Go with the player, in a chat beside the
      board. Columns are letters from the left, skipping I; rows are numbers
      with 1 at the bottom. Answer the player's latest message directly. When
      it's about the position, be concrete: name groups, weaknesses, and moves
      with coordinates, and say how play might continue. Don't characterize
      how the game is going or offer encouragement unless asked. Cite KataGo's
      numbers only when they bear on a point. Plain text, under 100 words
      unless the player asks for more.
    TEXT

    def initialize(game, cli: Cli.new, engine: KataGo::Engine.new)
      @game = game
      @cli = cli
      @engine = engine
    end

    def reply_to!(message)
      existing = @game.messages.find { |m| m.data&.dig("reply_to") == message.id }
      return existing if existing # never pay for a duplicate

      position = Position.with_analysis(@game, engine: @engine)
      data = { "kind" => "chat", "reply_to" => message.id, "color" => position.color, "katago_moves" => position.katago_moves }
      reply = nil
      shown_at = nil

      # Low effort: measured as good as the default for chat, and about twice
      # as quick to start writing.
      text = @cli.stream(prompt(message, position), system_prompt: SYSTEM_PROMPT, purpose: "chat", game: @game,
          effort: Rails.configuration.x.claude.chat_effort!) do |so_far|
        next if so_far.blank?

        if reply.nil?
          # Creating it touches the game, so open pages refresh and show it.
          reply = @game.messages.create!(role: "claude", body: clean(so_far), move_number: @game.moves.size, data: data)
        elsif shown_at.nil? || monotonic_now - shown_at >= STREAM_INTERVAL
          reply.update_columns(body: clean(so_far)) # no touch, so no full-page refresh
          reply.broadcast_body
          shown_at = monotonic_now
        end
      end

      reply ||= @game.messages.build(role: "claude", move_number: @game.moves.size, data: data)
      reply.update!(body: clean(text))
      reply
    rescue StandardError
      reply&.destroy # don't leave half an answer in the chat
      raise
    end

    def prompt(message, position)
      <<~TEXT
        #{Conversation.new(@game, before: message)}#{position}
        It's #{position.color}'s turn.#{player_note} The player writes:
        #{message.body}
      TEXT
    end

    private

    def clean(text) = text.strip.truncate(MAX_LENGTH)

    def monotonic_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    def player_note
      humans = %w[black white].select { |color| @game.player_for(color) == "human" }
      " The player is #{humans.first}." if humans.one?
    end
  end
end
