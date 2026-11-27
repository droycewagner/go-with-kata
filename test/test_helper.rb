ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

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
