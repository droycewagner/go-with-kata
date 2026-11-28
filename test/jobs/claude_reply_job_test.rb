require "test_helper"

class ClaudeReplyJobTest < ActiveJob::TestCase
  setup { @game = Game.create! }

  def perform(message = nil)
    with_fake_katago("best") { with_fake_claude(@mode || "chat") { ClaudeReplyJob.perform_now(@game, message) } }
    @game.reload
  end

  test "posts Claude's reply and ends the turn" do
    perform(@game.chat!("What should I play?"))

    assert_equal %w[user claude], @game.messages.pluck(:role)
    assert_equal "The cut at D4 is the urgent point.", @game.messages.last.body
    assert_not @game.thinking?
  end

  test "records a failure as Claude couldn't reply" do
    @mode = "error"
    perform(@game.chat!("What should I play?"))

    assert_equal %w[user], @game.messages.pluck(:role)
    assert_not @game.thinking?
    assert_equal "Claude couldn't reply: API Error: 529 Overloaded", @game.move_error
  end

  test "without a message, posts Claude's read on the position (Ask Claude)" do
    @game.request_advice!
    perform

    assert_equal [ [ "claude", true ] ], @game.messages.map { [ it.role, it.advice? ] }
    assert_not @game.thinking?
  end

  test "records an Ask Claude failure as Claude couldn't answer" do
    @mode = "error"
    @game.request_advice!
    perform

    assert_empty @game.messages
    assert_equal "Claude couldn't answer: API Error: 529 Overloaded", @game.move_error
  end

  test "starts KataGo's turn if KataGo was given the color to move while Claude answered" do
    @game.request_advice!
    @game.update!(black_player: "katago") # continue! did nothing then: Claude held the turn

    assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ]) { perform }
  end
end
