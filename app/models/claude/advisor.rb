module Claude
  # "Ask Claude": Claude's read on the position for the player to move,
  # posted to the game's chat. It doesn't play.
  class Advisor
    MAX_LENGTH = 1500

    # The longest an answer can legitimately take (one Claude call, plus
    # KataGo's analysis and starting the CLI), after which its lock expires.
    def self.max_duration
      Rails.configuration.x.claude.timeout! + 30.seconds
    end

    SYSTEM_PROMPT = <<~TEXT.squish
      You are analyzing a game of Go alongside the player. Columns are letters
      from the left, skipping I; rows are numbers with 1 at the bottom. Write
      like a strong player's analysis notes: name the groups, weaknesses, and
      candidate moves that matter now, with coordinates, and say what each
      move does and how play might continue. Don't characterize how the game
      is going (no "a tough spot" or "well ahead"), and don't give general
      advice or encouragement; state the specifics and the reasoning. Cite
      KataGo's numbers only when they bear on a point. Plain text, at most
      four sentences.
    TEXT

    SCHEMA = {
      type: "object",
      properties: { reply: { type: "string" } },
      required: %w[reply],
      additionalProperties: false
    }.freeze

    def initialize(game, cli: Cli.new, engine: KataGo::Engine.new)
      @game = game
      @cli = cli
      @engine = engine
    end

    def answer!
      return @game.claude_advice_entry if @game.claude_advice_entry # never pay for a duplicate

      position = Position.with_analysis(@game, engine: @engine)
      reply = @cli.call(prompt(position), system_prompt: SYSTEM_PROMPT, schema: SCHEMA, purpose: "advice", game: @game)

      @game.messages.create!(role: "claude", body: reply["reply"].to_s.strip.truncate(MAX_LENGTH),
        move_number: @game.moves.size,
        data: { "kind" => "advice", "color" => position.color, "katago_moves" => position.katago_moves })
    end

    def prompt(position)
      <<~TEXT
        #{Conversation.new(@game)}#{position}
        It's #{position.color}'s turn. The player to move asks for your read on the position.
      TEXT
    end
  end
end
