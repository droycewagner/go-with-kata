class AddApiDurationToClaudeCalls < ActiveRecord::Migration[8.1]
  def change
    add_column :claude_calls, :api_duration_ms, :integer
  end
end
