ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    FAKE_CLAUDE = Rails.root.join("test/support/fake_claude.rb").to_s

    # Points Claude::Cli at test/support/fake_claude.rb for the block.
    def with_fake_claude(mode, **settings)
      config = Rails.configuration.x.claude
      original = config.to_h
      config.command = [ RbConfig.ruby, FAKE_CLAUDE, mode ]
      settings.each { |key, value| config[key] = value }
      yield
    ensure
      original.each { |key, value| config[key] = value }
    end
  end
end
