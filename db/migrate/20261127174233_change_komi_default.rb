class ChangeKomiDefault < ActiveRecord::Migration[8.1]
  def change
    change_column_default :games, :komi, from: 7.0, to: 6.5
  end
end
