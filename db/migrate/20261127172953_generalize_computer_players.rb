class GeneralizeComputerPlayers < ActiveRecord::Migration[8.1]
  def up
    add_column :moves, :player, :string, null: false, default: "human"
    execute "UPDATE moves SET player = 'claude' WHERE by_claude"
    remove_column :moves, :by_claude

    rename_column :games, :claude_requested_at, :thinking_since
    rename_column :games, :claude_error, :move_error
    add_column :games, :thinking_player, :string
  end

  def down
    remove_column :games, :thinking_player
    rename_column :games, :move_error, :claude_error
    rename_column :games, :thinking_since, :claude_requested_at

    add_column :moves, :by_claude, :boolean, null: false, default: false
    execute "UPDATE moves SET by_claude = TRUE WHERE player = 'claude'"
    remove_column :moves, :player
  end
end
