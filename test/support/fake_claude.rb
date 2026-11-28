# Stands in for the `claude` executable in tests. The first argument picks
# the behavior; the rest are the real CLI arguments.
require "json"

mode = ARGV.shift
prompt = $stdin.read

def reply(structured_output, **extra)
  puts JSON.generate({ type: "result", is_error: false, total_cost_usd: 0.0123,
    structured_output: structured_output }.merge(extra))
end

# --output-format stream-json: the reply's text in pieces, as Claude writes it.
def stream(*pieces)
  $stdout.sync = true
  pieces.each do |text|
    puts JSON.generate({ type: "stream_event", event: { type: "content_block_delta", delta: { type: "text_delta", text: text } } })
  end
end

case mode
when "echo"
  echoed = { "args" => ARGV, "prompt" => prompt }
  reply(echoed, result: JSON.generate(echoed))
when "move" then reply({ "move" => ENV.fetch("FAKE_CLAUDE_MOVE", "E5"), "comment" => "Center." })
when "advice" then reply({ "reply" => "Take the center at E5." })
when "chat"
  stream("The cut at D4", " is the urgent point.")
  reply(nil, result: "The cut at D4 is the urgent point.")
  puts JSON.generate({ type: "system", subtype: "session_state_changed", state: "idle" }) # as the real CLI does
when "chat_broken"
  stream("The cut at D4")
  reply(nil, is_error: true, result: "API Error: 500 Internal server error")
  exit 1
when "error"
  reply(nil, is_error: true, result: "API Error: 529 Overloaded")
  exit 1
when "garbage" then puts "not json"
when "unstructured" then reply(nil)
when "slow" then sleep 5
end
