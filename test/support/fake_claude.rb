# Stands in for the `claude` executable in tests. The first argument picks
# the behavior; the rest are the real CLI arguments. Writes stream-json, as
# the real CLI does with --output-format stream-json.
require "json"

mode = ARGV.shift
prompt = $stdin.read
$stdout.sync = true

# The reply's text in pieces, as Claude writes it.
def stream(*pieces)
  pieces.each do |text|
    puts JSON.generate({ type: "stream_event", event: { type: "content_block_delta", delta: { type: "text_delta", text: text } } })
  end
end

def result(text, **extra)
  puts JSON.generate({ type: "result", is_error: false, total_cost_usd: 0.0123, result: text }.merge(extra))
  puts JSON.generate({ type: "system", subtype: "session_state_changed", state: "idle" }) # as the real CLI does
end

case mode
when "echo" then result(JSON.generate({ "args" => ARGV, "prompt" => prompt, "dir" => Dir.pwd }))
when "chat"
  stream("The cut at D4", " is the urgent point.")
  result("The cut at D4 is the urgent point.")
when "chat_broken"
  stream("The cut at D4")
  result("API Error: 500 Internal server error", is_error: true)
  exit 1
when "error"
  result("API Error: 529 Overloaded", is_error: true)
  exit 1
when "garbage" then puts "not json"
when "slow" then sleep 5
end
