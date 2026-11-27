class CreateMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :messages do |t|
      t.references :game, null: false, foreign_key: true
      t.string :role, null: false
      t.text :body, null: false
      t.integer :move_number, null: false # how many moves had been played

      t.timestamps
    end
  end
end
