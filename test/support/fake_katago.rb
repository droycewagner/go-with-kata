# Stands in for the `katago` executable in tests. The first argument picks
# the behavior; the rest are the real CLI arguments. Answers every query on
# stdin, like `katago analysis`.
require "json"

mode = ARGV.shift
$stdout.sync = true

def reply(query, fields)
  puts JSON.generate({ id: query["id"], isDuringSearch: false }.merge(fields))
end

if mode == "crash"
  warn "Error: could not load model"
  exit 1
end
sleep 5 if mode == "slow"

$stdin.each_line do |line|
  query = JSON.parse(line)
  case mode
  when "best"
    reply(query, isDuringSearch: true, moveInfos: [ { order: 0, move: "A1" } ])
    # Like real KataGo, the human model's prediction only with -human-model:
    # every weight on one point, and -1 on occupied points.
    if query["includePolicy"] && ARGV.include?("-human-model")
      size = query["boardXSize"]
      index = ->(c) { (size - c[1..].to_i) * size + "ABCDEFGHJKLMNOPQRST".index(c[0]) }
      human_policy = Array.new(size * size + 1, 0.0)
      human_policy[index[ENV.fetch("FAKE_KATAGO_HUMAN_MOVE", "G7")]] = 1.0
      stones = query["initialStones"].map(&:last) + query["moves"].map(&:last)
      stones.reject { |c| c == "pass" }.each { |c| human_policy[index[c]] = -1 }
    end
    reply(query,
      query: query,
      args: ARGV,
      humanPolicy: human_policy,
      pid: Process.pid,
      rootInfo: { winrate: 0.62, scoreLead: Float(ENV.fetch("FAKE_KATAGO_LEAD", "-1.26")), visits: 1234 },
      ownership: (Array.new(query["boardXSize"]**2, 0.0) if query["includeOwnership"]),
      moveInfos: [
        { order: 1, move: "C3", winrate: 0.55, scoreLead: -0.4, visits: 30, pv: %w[C3 G7] },
        { order: 0, move: ENV.fetch("FAKE_KATAGO_MOVE", "E5"), winrate: 0.62, scoreLead: 1.2, visits: 70, pv: %w[E5 C3] }
      ])
  when "score"
    # Top four rows white's, the rest black's (KataGo lists rows from the top).
    size = query["boardXSize"]
    reply(query, rootInfo: { winrate: 0.5, scoreLead: 0 }, moveInfos: [],
      ownership: Array.new(size * size) { |i| i < 4 * size ? -0.9 : 0.9 })
  when "error" then reply(query, error: "Illegal move 2: E5")
  end
end
