class AddMovesCountToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :moves_count, :integer, default: 0, null: false

    up_only do
      execute "UPDATE games SET moves_count = (SELECT COUNT(*) FROM moves WHERE moves.game_id = games.id)"
    end
  end
end
