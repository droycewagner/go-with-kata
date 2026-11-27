class CreateGames < ActiveRecord::Migration[8.1]
  def change
    create_table :games do |t|
      t.integer :board_size, null: false, default: 9
      t.decimal :komi, precision: 4, scale: 1, null: false, default: 7.0
      t.string :status, null: false, default: "playing"
      t.string :result

      t.timestamps
    end
  end
end
