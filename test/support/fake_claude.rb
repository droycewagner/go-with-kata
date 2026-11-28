# Stands in for the `claude` executable in tests. The first argument picks
# the behavior; the rest are the real CLI arguments.
require "json"

mode = ARGV.shift
prompt = $stdin.read

def reply(structured_output, **extra)
  puts JSON.generate({ type: "result", is_error: false, total_cost_usd: 0.0123,
    structured_output: structured_output }.merge(extra))
end

case mode
when "echo" then reply({ "args" => ARGV, "prompt" => prompt })
when "move" then reply({ "move" => ENV.fetch("FAKE_CLAUDE_MOVE", "E5"), "comment" => "Center." })
when "advice" then reply({ "reply" => "Take the center at E5." })
when "chat" then reply({ "reply" => "The cut at D4 is the urgent point." })
when "error"
  reply(nil, is_error: true, result: "API Error: 529 Overloaded")
  exit 1
when "garbage" then puts "not json"
when "unstructured" then reply(nil)
when "slow" then sleep 5
end
