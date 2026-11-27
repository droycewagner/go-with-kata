module KataGo
  # Runs queries through `katago analysis`, KataGo's JSON interface (see its
  # docs/Analysis_Engine.md).
  class Engine
    def initialize(config = Rails.configuration.x.katago)
      @config = config
    end

    def self.query(board_size:, komi:, moves:, max_visits:, include_ownership: false)
      {
        rules: "japanese",
        komi: komi.to_f,
        boardXSize: board_size,
        boardYSize: board_size,
        moves: moves.map { |color, coordinate| [ color.to_s[0].upcase, coordinate ] },
        maxVisits: max_visits,
        includeOwnership: include_ownership
      }
    end

    def analyze(game, max_visits: @config.max_visits!, include_ownership: false)
      query = Engine.query(board_size: game.board_size, komi: game.komi,
        moves: game.moves.map { |m| [ m.color, m.coordinate ] },
        max_visits: max_visits, include_ownership: include_ownership)
      answer = answers([ query ]).first
      raise Failed, answer["error"] if answer["error"]

      answer
    end

    # Runs several queries in one KataGo process and returns the final answer
    # to each, in order. Answers that are errors are returned, not raised.
    def answers(queries, timeout: @config.timeout!)
      queries = queries.each_with_index.map { |query, i| query.merge(id: i.to_s) }
      output = run(queries.map(&:to_json).join("\n") + "\n", timeout)
      by_id = output.stdout.lines.filter_map { |line| parse_json(line) }
        .reject { |answer| answer["isDuringSearch"] }
        .index_by { |answer| answer["id"] }

      queries.map do |query|
        by_id[query[:id]] or raise Failed, output.stderr.lines.last&.strip.presence || "KataGo gave no answer"
      end
    end

    private

    def arguments
      model = @config.model.presence or raise Failed, "no KataGo model found; set KATAGO_MODEL"
      log_dir = Rails.root.join("log/katago").tap(&:mkpath)
      [ *Array(@config.command!), "analysis", "-model", model, "-config", @config.config!,
        "-override-config", "logDir=#{log_dir}" ]
    end

    def run(input, timeout)
      dir = Rails.root.join("tmp/katago").tap(&:mkpath)
      Subprocess.run(arguments, input: input, timeout: timeout, chdir: dir)
    rescue Subprocess::Timeout
      raise Failed, "KataGo didn't answer within #{timeout.inspect}"
    rescue Errno::ENOENT
      raise Failed, "couldn't run #{Array(@config.command!).first.inspect}; is KataGo installed?"
    end

    def parse_json(line)
      JSON.parse(line)
    rescue JSON::ParserError
      nil
    end
  end
end
