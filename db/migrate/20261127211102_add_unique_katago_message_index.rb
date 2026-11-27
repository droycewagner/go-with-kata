class AddUniqueKatagoMessageIndex < ActiveRecord::Migration[8.1]
  # One "Ask KataGo" entry per position: repeated clicks can't add duplicates.
  # Duplicates from before the index (identical candidate lists) keep only the
  # earliest entry.
  def up
    execute <<~SQL
      DELETE FROM messages
      WHERE role = 'katago' AND id NOT IN (
        SELECT MIN(id) FROM messages WHERE role = 'katago' GROUP BY game_id, move_number
      )
    SQL
    add_index :messages, [ :game_id, :move_number ], unique: true, where: "role = 'katago'",
      name: "index_messages_one_katago_entry_per_position"
  end

  def down
    remove_index :messages, name: "index_messages_one_katago_entry_per_position"
  end
end
