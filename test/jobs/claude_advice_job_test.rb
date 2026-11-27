require "test_helper"

class ClaudeAdviceJobTest < ActiveJob::TestCase
  setup do
    @game = Game.create!
    @game.request_advice!
  end

  test "posts Claude's answer and ends the turn" do
    with_fake_katago("best") { with_fake_claude("advice") { ClaudeAdviceJob.perform_now(@game) } }
    @game.reload

    assert_equal [ "claude" ], @game.messages.pluck(:role)
    assert_not @game.thinking?
  end

  test "records a failure as Claude couldn't answer" do
    with_fake_katago("best") { with_fake_claude("error") { ClaudeAdviceJob.perform_now(@game) } }
    @game.reload

    assert_empty @game.messages
    assert_not @game.thinking?
    assert_equal "Claude couldn't answer: API Error: 529 Overloaded", @game.move_error
  end

  test "starts KataGo's turn if KataGo was given the color to move while Claude answered" do
    @game.update!(black_player: "katago") # continue! did nothing then: Claude held the turn

    assert_enqueued_with(job: ComputerMoveJob, args: [ @game, "katago" ]) do
      with_fake_katago("best") { with_fake_claude("advice") { ClaudeAdviceJob.perform_now(@game) } }
    end
  end
end
