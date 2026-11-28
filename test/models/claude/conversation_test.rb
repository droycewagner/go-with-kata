require "test_helper"

class Claude::ConversationTest < ActiveSupport::TestCase
  setup { @game = Game.create! }

  test "is empty before anyone has chatted" do
    assert_equal "", Claude::Conversation.new(@game).to_s
  end

  test "keeps only the latest messages, and says so" do
    stub_const(Claude::Conversation, :MAX_MESSAGES, 2) do
      %w[one two three].each { |body| @game.messages.create!(role: "user", body: body, move_number: 0) }

      assert_equal "The chat so far, oldest first (earlier messages left out):\n" \
        "[after move 0] Player: two\n[after move 0] Player: three\n\n", Claude::Conversation.new(@game).to_s
    end
  end

  private

  def stub_const(klass, name, value)
    original = klass.const_get(name)
    klass.send(:remove_const, name)
    klass.const_set(name, value)
    yield
  ensure
    klass.send(:remove_const, name)
    klass.const_set(name, original)
  end
end
