module KataGo
  # Builds queries for `katago analysis`, KataGo's JSON interface (see its
  # docs/Analysis_Engine.md), and sends them to the shared KataGo::Server.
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

    # Returns KataGo's final answer to each query, in order. Answers that are
    # errors are returned, not raised.
    def answers(queries, timeout: @config.timeout!)
      Server.ask(arguments, queries, timeout: timeout, chdir: Rails.root.join("tmp/katago").tap(&:mkpath))
    rescue Errno::ENOENT
      raise Failed, "couldn't run #{Array(@config.command!).first.inspect}; is KataGo installed?"
    end

    private

    def arguments
      model = @config.model.presence or raise Failed, "no KataGo model found; set KATAGO_MODEL"
      log_dir = Rails.root.join("log/katago").tap(&:mkpath)
      [ *Array(@config.command!), "analysis", "-model", model, "-config", @config.config!,
        "-override-config", "logDir=#{log_dir}" ]
    end
  end
end
