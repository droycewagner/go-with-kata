module Crosscheck
  # Compares Go::TerritoryScoring with the original Python goscorer on random
  # end-of-game positions with random dead-stone markings. Every field of
  # every point's LocScore must match.
  #
  #   GOSCORER=/path/to/goscorer.py bin/rails crosscheck:scoring
  class Scoring
    DRIVER = <<~PYTHON
      import json, sys, os
      sys.setrecursionlimit(100000)
      sys.path.insert(0, os.path.dirname(os.path.abspath(sys.argv[1])))
      import goscorer
      for line in sys.stdin:
          case = json.loads(line)
          result = goscorer.territory_scoring(case["stones"], case["dead"])
          print(json.dumps([[[s.is_territory_for, s.belongs_to_seki_group, s.is_false_eye,
              s.is_unscorable_false_eye, s.is_dame, s.eye_value] for s in row] for row in result]))
    PYTHON

    SIZES = [ 5, 7, 9, 9, 9, 13, 13 ].freeze

    def initialize(goscorer:, count:, seed: 1)
      @goscorer = goscorer
      @count = count
      @games = RandomGames.new(seed: seed)
    end

    def run
      cases = Array.new(@count) do |i|
        board = @games.play(SIZES[i % SIZES.size]).board
        dead = @games.mark_dead(board, [ 0, 0.1, 0.3 ][i % 3])
        stones, marked_dead = grids(board, dead)
        { stones: stones, dead: marked_dead }
      end

      expected = run_goscorer(cases)
      mismatches = cases.each_with_index.reject do |c, i|
        actual(c) == expected[i]
      end

      puts "#{cases.size} positions compared, #{mismatches.size} mismatches"
      mismatches.first(3).each { |c, i| describe_mismatch(c, expected[i]) }
      mismatches.empty?
    end

    private

    def grids(board, dead)
      color = { black: Go::TerritoryScoring::BLACK, white: Go::TerritoryScoring::WHITE, nil => Go::TerritoryScoring::EMPTY }
      stones = board.rows.map { |row| row.map { |s| color.fetch(s) } }
      marked_dead = board.rows.each_index.map do |i|
        y = board.size - 1 - i
        (0...board.size).map { |x| dead.include?([ x, y ]) }
      end
      [ stones, marked_dead ]
    end

    def actual(c)
      Go::TerritoryScoring.call(c[:stones], c[:dead]).map do |row|
        row.map { |s| [ s.is_territory_for, s.belongs_to_seki_group, s.is_false_eye, s.is_unscorable_false_eye, s.is_dame, s.eye_value ] }
      end
    end

    def run_goscorer(cases)
      dir = Rails.root.join("tmp/crosscheck").tap(&:mkpath)
      driver = dir.join("goscorer_driver.py")
      driver.write(DRIVER)
      output = Subprocess.run([ "python3", "-I", driver.to_s, @goscorer ],
        input: cases.map(&:to_json).join("\n") + "\n", timeout: 10.minutes, chdir: dir)
      raise "goscorer failed: #{output.stderr}" unless output.status.success?

      output.stdout.lines.map { |line| JSON.parse(line) }
    end

    def describe_mismatch(c, expected)
      puts "\nMismatch (X black, O white, lowercase = marked dead):"
      c[:stones].each_with_index do |row, y|
        puts row.each_with_index.map { |v, x| s = ".XO"[v]; c[:dead][y][x] ? s.downcase : s }.join(" ")
      end
      actual(c).each_with_index do |row, y|
        row.each_with_index do |fields, x|
          puts "  [#{y}][#{x}] ours #{fields.inspect} goscorer #{expected[y][x].inspect}" if fields != expected[y][x]
        end
      end
    end
  end
end
