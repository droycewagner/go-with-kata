module Claude
  # The player's chat: Claude answers a message the player wrote, seeing the
  # current position and the conversation so far.
  class Chat
    MAX_LENGTH = 2000

    # One Claude call, like Ask Claude's.
    def self.max_duration = Advisor.max_duration

    SYSTEM_PROMPT = <<~TEXT.squish
      You are talking about a game of Go with the player, in a chat beside the
      board. Columns are letters from the left, skipping I; rows are numbers
      with 1 at the bottom. Answer the player's latest message directly. When
      it's about the position, be concrete: name groups, weaknesses, and moves
      with coordinates, and say how play might continue. Don't characterize
      how the game is going or offer encouragement unless asked. Cite KataGo's
      numbers only when they bear on a point. Plain text; a few sentences
      unless the player asks for more.
    TEXT

    SCHEMA = Advisor::SCHEMA

    def initialize(game, cli: Cli.new, engine: KataGo::Engine.new)
      @game = game
      @cli = cli
      @engine = engine
    end

    def reply_to!(message)
      existing = @game.messages.find { |m| m.data&.dig("reply_to") == message.id }
      return existing if existing # never pay for a duplicate

      position = Position.with_analysis(@game, engine: @engine)
      reply = @cli.call(prompt(message, position), system_prompt: SYSTEM_PROMPT, schema: SCHEMA, purpose: "chat", game: @game)

      @game.messages.create!(role: "claude", body: reply["reply"].to_s.strip.truncate(MAX_LENGTH),
        move_number: @game.moves.size,
        data: { "kind" => "chat", "reply_to" => message.id, "color" => position.color, "katago_moves" => position.katago_moves })
    end

    def prompt(message, position)
      <<~TEXT
        #{Conversation.new(@game, before: message)}#{position}
        It's #{position.color}'s turn.#{player_note} The player writes:
        #{message.body}
      TEXT
    end

    private

    def player_note
      humans = %w[black white].select { |color| @game.player_for(color) == "human" }
      " The player is #{humans.first}." if humans.one?
    end
  end
end
