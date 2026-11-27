# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_11_27_221033) do
  create_table "claude_calls", force: :cascade do |t|
    t.integer "game_id"
    t.string "purpose", null: false
    t.integer "duration_ms"
    t.decimal "cost_usd", precision: 8, scale: 4
    t.string "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "api_duration_ms"
    t.index ["created_at"], name: "index_claude_calls_on_created_at"
    t.index ["game_id"], name: "index_claude_calls_on_game_id"
  end

  create_table "games", force: :cascade do |t|
    t.integer "board_size", default: 9, null: false
    t.decimal "komi", precision: 4, scale: 1, default: "6.5", null: false
    t.string "status", default: "playing", null: false
    t.string "result"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "thinking_since"
    t.string "move_error"
    t.string "thinking_player"
    t.json "score"
    t.datetime "last_played_at"
    t.json "analysis"
    t.datetime "scoring_since"
    t.integer "moves_count", default: 0, null: false
    t.integer "handicap", default: 0, null: false
    t.string "black_player", default: "human", null: false
    t.string "white_player", default: "human", null: false
    t.string "resigned_by"
  end

  create_table "messages", force: :cascade do |t|
    t.integer "game_id", null: false
    t.string "role", null: false
    t.text "body", null: false
    t.integer "move_number", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "data"
    t.index ["game_id", "move_number"], name: "index_messages_one_katago_entry_per_position", unique: true, where: "role = 'katago'"
    t.index ["game_id"], name: "index_messages_on_game_id"
  end

  create_table "moves", force: :cascade do |t|
    t.integer "game_id", null: false
    t.integer "number", null: false
    t.string "color", null: false
    t.string "coordinate", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "comment"
    t.string "player", default: "human", null: false
    t.json "evaluation"
    t.index ["game_id", "number"], name: "index_moves_on_game_id_and_number", unique: true
    t.index ["game_id"], name: "index_moves_on_game_id"
  end

  add_foreign_key "claude_calls", "games"
  add_foreign_key "messages", "games"
  add_foreign_key "moves", "games"
end
