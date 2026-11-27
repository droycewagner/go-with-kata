module Crosscheck
  # Compares our rules engine with GNU Go, whose defaults match our rules
  # (simple ko, no suicide). For random games, GNU Go must accept every move
  # we played, and at sampled positions the full set of legal moves for the
  # player to move must be identical.
  #
  #   bin/rails crosscheck:rules
  class Rules
    SIZES = [ 5, 7, 9, 9, 13, 13 ].freeze

    def initialize(games:, seed: 1, command: ENV.fetch("GNUGO", "gnugo"))
      @count = games
      @command = command
      @games = RandomGames.new(seed: seed)
    end

    def run
      checks = []
      commands = []
      @count.times do |i|
        game = @games.play(SIZES[i % SIZES.size])
        commands << "boardsize #{game.size}" << "clear_board"
        board = Go::Board.new(game.size)
        check_every = game.size > 9 ? 4 : 1

        game.moves.each_with_index do |(color, coordinate), n|
          if n % check_every == 0
            checks << { kind: :legal_set, game: game, n: n, color: color, ours: legal_moves(board, color) }
            commands << "all_legal #{color}"
          end
          checks << { kind: :play, game: game, n: n, color: color, coordinate: coordinate }
          commands << "play #{color} #{coordinate}"
          board = coordinate == "pass" ? board.pass : board.play(color, coordinate)
        end
      end

      responses = gnugo(commands)
      failures = checks.zip(responses.reject.with_index { |_, i| setup?(commands[i]) }).filter_map do |check, response|
        compare(check, response)
      end

      positions = checks.count { |c| c[:kind] == :legal_set }
      puts "#{@count} games, #{checks.count { |c| c[:kind] == :play }} moves played and " \
        "#{positions} positions' legal moves compared with GNU Go; #{failures.size} disagreements"
      failures.first(3).each { |failure| puts "\n#{failure}" }
      failures.empty?
    end

    private

    def legal_moves(board, color)
      (0...board.size).to_a.product((0...board.size).to_a).filter_map do |point|
        next unless board.empty?(point)

        board.play(color, point)
        Go::Coordinate.to_s(point)
      rescue Go::IllegalMove
        nil
      end.sort
    end

    def setup?(command) = command.start_with?("boardsize", "clear_board")

    def gnugo(commands)
      dir = Rails.root.join("tmp/crosscheck").tap(&:mkpath)
      output = Subprocess.run([ @command, "--mode", "gtp" ], input: (commands + [ "quit" ]).join("\n") + "\n",
        timeout: 30.minutes, chdir: dir)
      # Each GTP response starts with "=" (success) or "?" (error); the last is for "quit".
      output.stdout.lines.grep(/\A[=?]/).map(&:strip).first(commands.size)
    rescue Errno::ENOENT
      abort "couldn't run #{@command.inspect}; install GNU Go (brew install gnu-go) or set GNUGO"
    end

    def compare(check, response)
      game = check[:game]
      context = "#{game.size}x#{game.size}, after #{check[:n]} moves " \
        "(#{game.moves.first(check[:n]).map { |c, m| "#{c.to_s[0].upcase} #{m}" }.join(", ")})"

      case check[:kind]
      when :play
        "GNU Go rejected #{check[:color]} #{check[:coordinate]} (#{response}); #{context}" unless response.start_with?("=")
      when :legal_set
        theirs = response.delete_prefix("=").split.map(&:upcase).sort
        return if theirs == check[:ours]

        "Legal moves for #{check[:color]} differ; only ours: #{(check[:ours] - theirs).join(" ")}, " \
          "only GNU Go's: #{(theirs - check[:ours]).join(" ")}; #{context}"
      end
    end
  end
end
