ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

# The human SL model may be installed on this machine but not in CI; tests
# that need it opt in with with_human_model or with_fake_katago(human_model:).
Rails.configuration.x.katago.human_model = nil

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    # Offer the human-like KataGo players for the block.
    def with_human_model
      config = Rails.configuration.x.katago
      config.human_model = "fake-human.bin.gz"
      yield
    ensure
      config.human_model = nil
    end

    # Point Claude::Cli or KataGo::Engine at test/support/fake_*.rb for the block.
    def with_fake_claude(mode, **settings, &block) = with_fake(:claude, mode, **settings, &block)
    # Each block gets a fresh KataGo::Server, so the fake sees current ENV.
    def with_fake_katago(mode, **settings, &block)
      KataGo::Server.stop
      with_fake(:katago, mode, model: "fake.bin.gz", **settings, &block)
    ensure
      KataGo::Server.stop
    end

    private

    def with_fake(program, mode, **settings)
      config = Rails.configuration.x.public_send(program)
      original = config.to_h
      config.command = [ RbConfig.ruby, Rails.root.join("test/support/fake_#{program}.rb").to_s, mode ]
      settings.each { |key, value| config[key] = value }
      yield
    ensure
      original.each { |key, value| config[key] = value }
    end
  end
end
