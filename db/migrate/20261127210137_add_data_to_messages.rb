class AddDataToMessages < ActiveRecord::Migration[8.1]
  def change
    add_column :messages, :data, :json
  end
end
