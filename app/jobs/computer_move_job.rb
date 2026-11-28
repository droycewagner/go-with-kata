class ComputerMoveJob < ApplicationJob
  def perform(game, player)
    take_turn(game, "move") { KataGo::MovePicker.new(game, player: player).play! }
  end
end
