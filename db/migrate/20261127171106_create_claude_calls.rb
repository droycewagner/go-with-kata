class CreateClaudeCalls < ActiveRecord::Migration[8.1]
  def change
    create_table :claude_calls do |t|
      t.references :game, foreign_key: true
      t.string :purpose, null: false
      t.integer :duration_ms
      t.decimal :cost_usd, precision: 8, scale: 4
      t.string :error

      t.timestamps
    end
    add_index :claude_calls, :created_at
  end
end
