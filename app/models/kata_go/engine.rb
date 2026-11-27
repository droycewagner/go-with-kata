module KataGo
  # Runs one query through `katago analysis`, KataGo's JSON interface, and
  # returns its answer as a Hash. See KataGo's docs/Analysis_Engine.md.
  class Engine
    def initialize(config = Rails.configuration.x.katago)
      @config = config
    end

    def analyze(game, max_visits: @config.max_visits!, include_ownership: false)
      query = {
        id: "query",
        rules: "japanese",
        komi: game.komi.to_f,
        boardXSize: game.board_size,
        boardYSize: game.board_size,
        moves: game.moves.map { |m| [ m.color == "black" ? "B" : "W", m.coordinate ] },
        maxVisits: max_visits,
        includeOwnership: include_ownership
      }
      parse(run(query.to_json + "\n"))
    end

    private

    def arguments
      model = @config.model.presence or raise Failed, "no KataGo model found; set KATAGO_MODEL"
      log_dir = Rails.root.join("log/katago").tap(&:mkpath)
      [ *Array(@config.command!), "analysis", "-model", model, "-config", @config.config!,
        "-override-config", "logDir=#{log_dir}" ]
    end

    def run(input)
      dir = Rails.root.join("tmp/katago").tap(&:mkpath)
      Subprocess.run(arguments, input: input, timeout: @config.timeout!, chdir: dir)
    rescue Subprocess::Timeout
      raise Failed, "KataGo didn't answer within #{@config.timeout!.inspect}"
    rescue Errno::ENOENT
      raise Failed, "couldn't run #{Array(@config.command!).first.inspect}; is KataGo installed?"
    end

    def parse(output)
      answer = output.stdout.lines.filter_map { |line| JSON.parse(line) rescue nil }
        .find { |reply| reply["id"] == "query" && !reply["isDuringSearch"] }
      raise Failed, output.stderr.lines.last&.strip.presence || "KataGo gave no answer" unless answer
      raise Failed, answer["error"] if answer["error"]

      answer
    end
  end
end
