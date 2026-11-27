class AddClaudeTurnToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :claude_requested_at, :datetime
    add_column :games, :claude_error, :string
  end
end
