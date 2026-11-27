class AddScoringSinceToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :scoring_since, :datetime

    # Games being counted right now started at about their last update.
    up_only { execute "UPDATE games SET scoring_since = updated_at WHERE status = 'scoring'" }
  end
end
