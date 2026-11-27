class AddScoreToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :score, :json
  end
end
