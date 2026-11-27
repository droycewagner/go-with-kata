module Claude
  # "Ask Claude": Claude's read on the position for the player to move,
  # posted to the game's chat. It doesn't play.
  class Advisor
    MAX_LENGTH = 1500

    SYSTEM_PROMPT = <<~TEXT.squish
      You are a friendly, knowledgeable Go teacher watching a game with the
      player. Columns are letters from the left, skipping I; rows are numbers
      with 1 at the bottom. Answer the player in two to four sentences of
      plain text: what matters in the position now, and what you would
      consider playing, with coordinates.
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
      position = Position.with_analysis(@game, engine: @engine)
      reply = @cli.call(prompt(position), system_prompt: SYSTEM_PROMPT, schema: SCHEMA, purpose: "advice", game: @game)

      @game.messages.create!(role: "claude", body: reply["reply"].to_s.strip.truncate(MAX_LENGTH),
        move_number: @game.moves.size)
    end

    def prompt(position)
      <<~TEXT
        #{position}
        It's #{position.color}'s turn. The player to move asks for your read on the position.
      TEXT
    end
  end
end
