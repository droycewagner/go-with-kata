require "test_helper"

class Claude::CliTest < ActiveSupport::TestCase
  def call_cli(prompt = "Your move", game: nil)
    Claude::Cli.new.call(prompt, system_prompt: "Play Go.", schema: { type: "object" }, purpose: "test", game: game)
  end

  test "returns the structured output and logs the call" do
    game = Game.create!
    output = with_fake_claude("move") { call_cli(game: game) }

    assert_equal({ "move" => "E5", "comment" => "Center." }, output)
    call = ClaudeCall.last
    assert_equal [ "test", game, 0.0123 ], [ call.purpose, call.game, call.cost_usd ]
    assert_nil call.error
    assert call.duration_ms
  end

  test "sends the prompt on stdin with tools disabled and the schema attached" do
    output = with_fake_claude("echo") { call_cli("Hello") }

    assert_equal "Hello", output["prompt"]
    args = output["args"]
    assert_equal "", args[args.index("--tools") + 1]
    assert_equal({ "type" => "object" }, JSON.parse(args[args.index("--json-schema") + 1]))
    assert_includes args, "--no-session-persistence"
  end

  test "streams plain text, yielding the reply so far, and logs the call" do
    seen = []
    text = with_fake_claude("chat") do
      Claude::Cli.new.stream("Hi", system_prompt: "Chat.", purpose: "chat") { seen << it.dup }
    end

    assert_equal [ "The cut at D4", "The cut at D4 is the urgent point." ], seen
    assert_equal "The cut at D4 is the urgent point.", text
    assert_equal [ "chat", 0.0123, nil ], [ ClaudeCall.last.purpose, ClaudeCall.last.cost_usd, ClaudeCall.last.error ]
  end

  test "streaming asks for stream-json without a schema, at the effort given" do
    text = with_fake_claude("echo", effort: nil) do
      Claude::Cli.new.stream("Hi", system_prompt: "Chat.", purpose: "chat", effort: "low") { }
    end
    args = JSON.parse(text)["args"]

    assert_equal [ "stream-json", "low" ], [ args[args.index("--output-format") + 1], args[args.index("--effort") + 1] ]
    assert_not_includes args, "--json-schema"
  end

  test "a stream that fails partway raises the CLI's message" do
    error = assert_raises(Claude::Failed) do
      with_fake_claude("chat_broken") { Claude::Cli.new.stream("Hi", system_prompt: "Chat.", purpose: "chat") { } }
    end
    assert_equal "API Error: 500 Internal server error", error.message
  end

  test "raises the CLI's message when it reports an error" do
    error = assert_raises(Claude::Failed) { with_fake_claude("error") { call_cli } }

    assert_equal "API Error: 529 Overloaded", error.message
    assert_equal error.message, ClaudeCall.last.error
  end

  test "raises on output that isn't JSON or lacks structured output" do
    assert_raises(Claude::Failed) { with_fake_claude("garbage") { call_cli } }
    assert_raises(Claude::Failed, match: /format/) { with_fake_claude("unstructured") { call_cli } }
  end

  test "gives up when the CLI takes too long" do
    assert_raises(Claude::Failed, match: /didn't answer/) do
      with_fake_claude("slow", timeout: 0.5.seconds) { call_cli }
    end
  end

  test "explains when the CLI isn't installed" do
    with_fake_claude("move") do
      Rails.configuration.x.claude.command = "no-such-claude-binary"
      assert_raises(Claude::Failed, match: /installed/) { call_cli }
    end
  end

  test "refuses to call once the hourly limit is reached" do
    with_fake_claude("move", max_calls_per_hour: 2) do
      2.times { ClaudeCall.create!(purpose: "test") }

      assert_raises(Claude::RateLimited) { call_cli }
      assert_equal 2, ClaudeCall.count
    end
  end

  test "calls from over an hour ago don't count toward the limit" do
    with_fake_claude("move", max_calls_per_hour: 1) do
      ClaudeCall.create!(purpose: "test", created_at: 61.minutes.ago)
      assert_nothing_raised { call_cli }
    end
  end
end
