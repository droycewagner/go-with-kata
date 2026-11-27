class AddClaudeFieldsToMoves < ActiveRecord::Migration[8.1]
  def change
    add_column :moves, :by_claude, :boolean, null: false, default: false
    add_column :moves, :comment, :text
  end
end
