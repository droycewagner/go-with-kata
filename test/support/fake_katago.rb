# Stands in for the `katago` executable in tests. The first argument picks
# the behavior; the rest are the real CLI arguments.
require "json"

mode = ARGV.shift
query = JSON.parse($stdin.gets)

def reply(fields)
  puts JSON.generate({ id: "query", isDuringSearch: false }.merge(fields))
end

case mode
when "best"
  reply(isDuringSearch: true, moveInfos: [ { order: 0, move: "A1" } ])
  reply(
    query: query,
    rootInfo: { winrate: 0.62, scoreLead: Float(ENV.fetch("FAKE_KATAGO_LEAD", "-1.26")) },
    moveInfos: [
      { order: 1, move: "C3" },
      { order: 0, move: ENV.fetch("FAKE_KATAGO_MOVE", "E5") }
    ]
  )
when "score"
  # Top four rows white's, the rest black's (KataGo lists rows from the top).
  size = query["boardXSize"]
  reply(rootInfo: { winrate: 0.5, scoreLead: 0 }, moveInfos: [],
    ownership: Array.new(size * size) { |i| i < 4 * size ? -0.9 : 0.9 })
when "error" then reply(error: "Illegal move 2: E5")
when "crash"
  warn "Error: could not load model"
  exit 1
when "slow" then sleep 5
end
