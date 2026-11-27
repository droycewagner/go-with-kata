# One row per invocation of the Claude CLI: an audit log and the basis for the
# hourly rate limit.
class ClaudeCall < ApplicationRecord
  belongs_to :game, optional: true

  scope :in_last_hour, -> { where(created_at: 1.hour.ago..) }

  def self.check_rate_limit!
    limit = Rails.configuration.x.claude.max_calls_per_hour!
    return if in_last_hour.count < limit

    raise Claude::RateLimited, "the limit of #{limit} Claude calls per hour has been reached"
  end
end
