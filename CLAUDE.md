# go-server

A small personal web app for playing the game of Go against Claude, with a chat
panel beside the board. Runs locally; Claude is reached through the Claude Code
CLI (`claude -p`) using the owner's Claude subscription.

See `docs/plan.md` for the build plan and the reasoning behind the design.

## Rules for Claude in this repo

- **Never run git or gh commands.** The owner does all version control
  (init, add, commit, branch, push, PRs). This is also enforced by a deny rule in
  `.claude/settings.json`. When a chunk of work is ready, say so and suggest a
  commit message instead.
- The owner is an experienced Rails developer. Prefer plain Rails 8 conventions
  and defaults over cleverness; keep code easy to read. Explain anything that
  departs from standard Rails.
- Ask before adding gems, npm/importmap packages, or new external services.
- Keep changes small and runnable; run the tests before saying something works.

## Stack

- Ruby on Rails 8, SQLite, Hotwire (Turbo + Stimulus), importmap, Propshaft
- Solid Queue (background jobs) and Solid Cable (Turbo Stream broadcasts)
- Minitest

## Commands

Claude's shell doesn't load the owner's mise activation, so prefix commands
with `mise exec --` (e.g. `mise exec -- bin/rails test`). The owner runs the
dev server in their own terminal; to try the app, start a temporary server on
another port (e.g. 3001) and stop it afterwards.

- `bin/setup`: install dependencies and prepare the database
- `bin/dev`: run the app at http://localhost:3000
- `bin/rails test`: run the test suite

## Domain conventions

- The Go rules engine is plain Ruby under `app/models/go/` with no Rails
  dependencies. The server is the source of truth for legality; the browser
  only renders the board and sends clicks.
- Coordinates use GTP style: columns `A`–`T` skipping `I`, rows numbered from
  1 at the bottom (so `A1` is the bottom-left corner on any board size). A pass
  is `pass`.
- Games store their move list; board positions are derived by replaying moves.
- Board size is a column on `Game` (9 for now). Don't hardcode 9 outside
  defaults.

## Claude integration

- All calls to Claude go through a single wrapper class, so the transport
  (CLI now, maybe the Anthropic API later) can be swapped in one place.
- Run `claude -p` with tools disabled and with a working directory outside this
  repo, so it doesn't load this file or touch the project.
- Prompts are rebuilt from the database each time (game state, move list, chat
  history) rather than relying on a long-lived CLI session.
- Claude's moves are validated by the rules engine. An illegal move is sent
  back with the reason (3 attempts in all); after that the turn fails with an
  error. Claude never passes unless it chose to.
- Every CLI call goes through `Claude::Cli`, which logs it as a `ClaudeCall`
  and refuses once `max_calls_per_hour` is reached (`config/initializers/claude.rb`).
  Tests use `test/support/fake_claude.rb` instead of the real CLI.
