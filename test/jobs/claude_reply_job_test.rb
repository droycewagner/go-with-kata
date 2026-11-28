require "test_helper"

class ClaudeReplyJobTest < ActiveJob::TestCase
  setup do
    @game = Game.create!
    @message = @game.chat!("What should I play?")
  end

  test "posts Claude's reply and ends the turn" do
    with_fake_katago("best") { with_fake_claude("chat") { ClaudeReplyJob.perform_now(@message) } }
    @game.reload

    assert_equal %w[user claude], @game.messages.pluck(:role)
    assert_equal "The cut at D4 is the urgent point.", @game.messages.last.body
    assert_not @game.thinking?
  end

  test "records a failure as Claude couldn't reply" do
    with_fake_katago("best") { with_fake_claude("error") { ClaudeReplyJob.perform_now(@message) } }
    @game.reload

    assert_equal %w[user], @game.messages.pluck(:role)
    assert_not @game.thinking?
    assert_equal "Claude couldn't reply: API Error: 529 Overloaded", @game.move_error
  end
end
