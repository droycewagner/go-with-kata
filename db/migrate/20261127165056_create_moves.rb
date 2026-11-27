class CreateMoves < ActiveRecord::Migration[8.1]
  def change
    create_table :moves do |t|
      t.references :game, null: false, foreign_key: true
      t.integer :number, null: false
      t.string :color, null: false
      t.string :coordinate, null: false

      t.timestamps
    end
    add_index :moves, [ :game_id, :number ], unique: true
  end
end
