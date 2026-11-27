# Every Claude message so far is an "Ask Claude" answer; mark them so chat
# replies can be told apart.
class MarkClaudeAdviceMessages < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE messages SET data = json_set(COALESCE(data, '{}'), '$.kind', 'advice')
      WHERE role = 'claude'
    SQL
  end

  def down
    execute "UPDATE messages SET data = json_remove(data, '$.kind') WHERE role = 'claude'"
  end
end
