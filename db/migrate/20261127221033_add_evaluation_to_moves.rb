# KataGo's evaluation after its move, as data instead of a sentence in the
# comment, so the chat can show it compactly.
class AddEvaluationToMoves < ActiveRecord::Migration[8.1]
  class Move < ActiveRecord::Base; end

  COMMENT = /\ABlack's win rate: (\d+)%\. (?:(Black|White) leads by ([\d.]+) points?\.|The score is even\.)\z/

  def up
    add_column :moves, :evaluation, :json

    Move.where(player: "katago").where.not(comment: nil).find_each do |move|
      next unless (match = COMMENT.match(move.comment))

      lead = match[3].to_f * (match[2] == "White" ? -1 : 1)
      move.update_columns(evaluation: { "win_rate" => match[1].to_f / 100, "score_lead" => lead }, comment: nil)
    end
  end

  def down
    Move.where.not(evaluation: nil).find_each do |move|
      win_rate, lead = move.evaluation.values_at("win_rate", "score_lead")
      standing = lead.zero? ? "The score is even." : "#{lead.positive? ? "Black" : "White"} leads by #{lead.abs} points."
      move.update_columns(comment: "Black's win rate: #{(win_rate * 100).round}%. #{standing}")
    end

    remove_column :moves, :evaluation
  end
end
