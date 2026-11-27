# Plan

Status: steps 0–3 done, step 4 started (a "Claude's move" button; an automatic Claude color is next).

## Goal for the first session

A Rails 8 app where you can play a 9×9 game against Claude in the browser. Chat
comes right after. Each step below ends with something you can run.

## Step 0: Prerequisites (owner)

The machine currently has only the system Ruby (2.6), which is too old for
Rails 8, and Node isn't needed.

1. Install a Ruby version manager and a current Ruby, for example:
   `brew install mise && mise use -g ruby@latest` (rbenv also works)
2. `gem install rails`
3. In this folder: `git init`. Do this before `rails new`: if the folder is
   already a repo, `rails new` won't run `git init` itself, but it still writes
   `.gitignore`.
4. Whenever you like: `gh repo create go-server --private --source . --push`
   (or create the repo on github.com and add the remote).

## Step 1: Generate the app

`rails new . --name=go_server --skip-kamal --skip-thruster`
(SQLite, importmap and Hotwire are the defaults. Kamal and Thruster are for
deployment, which we don't need yet, so we can leave them out.)
If `rails new` asks about overwriting files, don't overwrite CLAUDE.md.

Check: `bin/dev` shows the Rails welcome page.

## Step 2: Go rules engine (plain Ruby, test-first)

`app/models/go/board.rb` (immutable position: size, stones, play(move) → new
board or error), plus `Go::Coordinate` for GTP ↔ (x, y). It covers:
- placing stones, finding groups and their liberties, capturing
- rejecting suicide and occupied points
- simple ko (a move can't recreate the position from right before it)

About 150 lines with solid Minitest coverage. No gem: the Ruby Go gems are
unmaintained, and this is the part most worth being able to read.
Scoring is left out on purpose for now (see Later).

## Step 3: A playable board (hot-seat, no Claude yet)

- `Game` (board_size, komi, status, human_color, result)
- `Move` (game, number, color, coordinate, where `"pass"` is allowed)
- `Game#board` replays moves through `Go::Board`
- `GamesController` (new/create/show) and `MovesController#create`
- Board view: a CSS grid of buttons, one per intersection, each a tiny form
  posting a coordinate. Stones are styled divs. No JS library: Turbo replaces
  the board after each move. Easy to read, and it's all server-rendered.

Check: two people can play a full game in one browser, and captures and ko
work. **First commit point.**

## Step 4: Claude plays

- `ClaudeCli` wrapper: runs `claude -p` via `Open3` with JSON output, tools
  disabled, and a scratch working directory (`tmp/claude/`). Returns text, or
  raises on errors or timeouts.
- `ClaudeMoveJob` (Solid Queue): builds a prompt (rules summary, ASCII board,
  move list, whose turn it is, "reply with JSON {move, comment}"), parses the
  reply, validates it with the engine, retries up to 3 times, then passes.
- Broadcasts the updated board with Turbo Streams, so the page updates while
  Claude "thinks" (a spinner until then).

Check: you play black and Claude answers. **Commit point.**

## Step 5: Chat panel

- `Message` (game, role: user/assistant, body)
- Side panel with the message list and a form; `ClaudeChatJob` answers and
  broadcasts the reply.
- Claude's `comment` from its move replies also shows up in the chat.
- The chat prompt includes the current position and move list, so "why did you
  play there?" already works. (This is a light version of the "game context"
  goal.)

Check: a full game with conversation. **Commit point.** End of the first
session.

## Decisions made now with later in mind

| Later goal | What we do now so it's easy |
|---|---|
| Game context in chat | Prompts are built from the DB each time (stateless), so we control exactly what Claude sees. |
| Past games in context | Store moves, not just positions. SGF export is then about 20 lines, and SGF is the format to hand Claude for old games. |
| 13×13 / 19×19 | `board_size` column; the engine and view are size-agnostic. |
| Better move quality / scoring | Engine kept separate from Claude. Later, add KataGo or GNU Go over GTP for scoring, hints, or giving Claude an evaluation to discuss. |
| API key instead of subscription | Every call goes through one wrapper class. Swapping in the official `anthropic` Ruby gem is a single-file change. |
| Streaming chat replies | `claude -p --output-format stream-json` + Turbo Stream appends. Not needed for v1. |
| Multiple games / history page | Games are already records; it's just an index page. |

Why the CLI and not the Agent SDK: the Agent SDK is TypeScript/Python only,
and it's built for agents that use tools. We only need "prompt in, text out",
which `claude -p` does from Ruby with no extra runtime.

## Later (unordered)

- Scoring at the end of the game (agree on dead stones, or use an engine)
- SGF export/import; "include these past games" when starting a game
- Undo, resign, handicap and komi options
- Model choice per game; showing Claude's reasoning
- Nicer board (SVG or a JS board like WGo.js/Shudan via a Stimulus controller)
