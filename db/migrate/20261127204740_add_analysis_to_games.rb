class AddAnalysisToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :analysis, :json
  end
end
