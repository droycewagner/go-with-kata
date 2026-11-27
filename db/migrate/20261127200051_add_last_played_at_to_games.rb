class AddLastPlayedAtToGames < ActiveRecord::Migration[8.1]
  def up
    add_column :games, :last_played_at, :datetime
    execute <<~SQL
      UPDATE games SET last_played_at = (SELECT MAX(created_at) FROM moves WHERE moves.game_id = games.id)
    SQL
  end

  def down
    remove_column :games, :last_played_at
  end
end
