require "test_helper"

class Claude::CliTest < ActiveSupport::TestCase
  def stream(prompt = "Hi", game: nil, &block)
    Claude::Cli.new.stream(prompt, system_prompt: "Chat.", purpose: "chat", game: game, &block)
  end

  test "streams plain text, yielding the reply so far, and logs the call" do
    game = Game.create!
    seen = []
    text = with_fake_claude("chat") { stream(game: game) { seen << it.dup } }

    assert_equal [ "The cut at D4", "The cut at D4 is the urgent point." ], seen
    assert_equal "The cut at D4 is the urgent point.", text
    call = ClaudeCall.last
    assert_equal [ "chat", game, 0.0123, nil ], [ call.purpose, call.game, call.cost_usd, call.error ]
    assert call.duration_ms
  end

  test "sends the prompt on stdin, locked down, at the configured effort" do
    output = JSON.parse(with_fake_claude("echo", effort: "low") { stream("Hello") })
    args = output["args"]

    assert_equal "Hello", output["prompt"]
    assert_equal "", args[args.index("--tools") + 1]
    assert_equal [ "project", "low", "stream-json" ],
      %w[--setting-sources --effort --output-format].map { args[args.index(it) + 1] }
    assert_includes args, "--no-session-persistence"
  end

  test "leaves out --effort when it's blank" do
    args = JSON.parse(with_fake_claude("echo", effort: "") { stream })["args"]

    assert_not_includes args, "--effort"
  end

  # The CLI reads CLAUDE.md files from its directory up; this repo's notes
  # would otherwise be in every prompt.
  test "runs outside the project" do
    dir = JSON.parse(with_fake_claude("echo") { stream })["dir"]

    assert_not File.realpath(dir).start_with?(File.realpath(Rails.root))
  end

  test "a stream that fails partway raises the CLI's message" do
    error = assert_raises(Claude::Failed) { with_fake_claude("chat_broken") { stream { } } }

    assert_equal "API Error: 500 Internal server error", error.message
  end

  test "raises the CLI's message when it reports an error" do
    error = assert_raises(Claude::Failed) { with_fake_claude("error") { stream } }

    assert_equal "API Error: 529 Overloaded", error.message
    assert_equal error.message, ClaudeCall.last.error
  end

  test "raises on output without a result" do
    assert_raises(Claude::Failed) { with_fake_claude("garbage") { stream } }
  end

  test "gives up when the CLI takes too long" do
    assert_raises(Claude::Failed, match: /didn't answer/) do
      with_fake_claude("slow", timeout: 0.5.seconds) { stream }
    end
  end

  test "explains when the CLI isn't installed" do
    with_fake_claude("chat") do
      Rails.configuration.x.claude.command = "no-such-claude-binary"
      assert_raises(Claude::Failed, match: /installed/) { stream }
    end
  end

  test "refuses to call once the hourly limit is reached" do
    with_fake_claude("chat", max_calls_per_hour: 2) do
      2.times { ClaudeCall.create!(purpose: "test") }

      assert_raises(Claude::RateLimited) { stream }
      assert_equal 2, ClaudeCall.count
    end
  end

  test "calls from over an hour ago don't count toward the limit" do
    with_fake_claude("chat", max_calls_per_hour: 1) do
      ClaudeCall.create!(purpose: "test", created_at: 61.minutes.ago)
      assert_nothing_raised { stream }
    end
  end
end
