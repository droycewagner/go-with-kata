class AddSetupToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :handicap, :integer, default: 0, null: false
    add_column :games, :black_player, :string, default: "human", null: false
    add_column :games, :white_player, :string, default: "human", null: false
    add_column :games, :resigned_by, :string
  end
end
