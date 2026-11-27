namespace :crosscheck do
  desc "Compare our rules engine with GNU Go on random games (needs gnugo)"
  task :rules, [ :games ] => :environment do |_, args|
    exit(1) unless Crosscheck::Rules.new(games: (args[:games] || 100).to_i).run
  end

  desc "Compare Go::TerritoryScoring with the original goscorer (GOSCORER=path/to/goscorer.py)"
  task :scoring, [ :count ] => :environment do |_, args|
    goscorer = ENV.fetch("GOSCORER") { abort "Set GOSCORER to the path of goscorer.py" }
    exit(1) unless Crosscheck::Scoring.new(goscorer: goscorer, count: (args[:count] || 300).to_i).run
  end
end
