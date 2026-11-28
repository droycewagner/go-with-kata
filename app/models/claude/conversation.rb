module Claude
  # The game's chat so far (the player's messages and Claude's answers), for
  # a prompt. Every prompt is rebuilt from the database, so this stands in
  # for a session: Claude sees what it said before.
  class Conversation
    # An arbitrary cap to keep long games' prompts in bounds; worth measuring.
    MAX_MESSAGES = 20

    def initialize(game, before: nil)
      @game = game
      @before = before
    end

    def to_s
      return "" if messages.empty?

      lines = messages.map { |message| "[after move #{message.move_number}] #{speaker(message)}: #{message.body}" }
      "The chat so far, oldest first#{" (earlier messages left out)" if truncated?}:\n#{lines.join("\n")}\n\n"
    end

    private

    def speaker(message) = message.role == "user" ? "Player" : "You (Claude)"

    def messages
      @messages ||= chat.last(MAX_MESSAGES)
    end

    def truncated? = chat.size > MAX_MESSAGES

    # KataGo's candidate tables are left out: the position restates KataGo's
    # current analysis.
    def chat
      @chat ||= @game.messages.select { |message| message.role.in?(%w[user claude]) && (@before.nil? || message.id < @before.id) }
    end
  end
end
