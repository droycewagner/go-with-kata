# go-server

A small personal web app for playing Go against computer opponents (Claude and
KataGo) in the browser, with a chat panel planned beside the board. Runs
locally. Claude is reached through the Claude Code CLI using the owner's
subscription; KataGo runs as a local program.

## Rules for Claude in this repo

- **Never run git or gh commands.** The owner does all version control. This
  is also enforced by a deny rule in `.claude/settings.json`. When a chunk of
  work is ready, say so and suggest a commit message.
- The owner is an experienced Rails developer. Prefer plain Rails 8
  conventions and defaults over cleverness; keep code easy to read. Explain
  anything that departs from standard Rails.
- Keep code self-documenting. Comment only what the code can't say (a
  non-obvious rule, a reason, a gotcha).
- Ask before adding gems, importmap packages, or new external services.
- Keep changes small and runnable; run the tests, RuboCop, and Brakeman before
  saying something works.
- Before running anything that may take more than a minute (experiments,
  crosschecks, batches of Claude or KataGo calls), estimate the time and say
  so, and look for a smaller version first (fewer positions, a sample). If
  something runs much longer than expected, stop and find out why: it often
  means unneeded work or a bug (e.g. the crosscheck's 7 minutes was mostly a
  generator bug and endless 19×19 games).
- Changes to `config/initializers/` or gems need a server restart; tell the
  owner when that's the case.

## Keeping these notes current

Update this file and `CLAUDE.local.md` as part of the work, not afterwards:

- **This file** (committed): what the project is, conventions, the current
  status and next steps, and the *reasons* behind non-obvious decisions
  (especially ones that were measured or learned the hard way). If a decision
  changes, update its entry rather than adding a contradicting one.
- **`CLAUDE.local.md`** (gitignored): anything specific to the owner's machine
  or personal workflow: local paths, installed versions, timings measured
  here, how to drive the app from Claude's shell, troubleshooting notes.
- Also keep `README.md` (setup and configuration) and `docs/plan.md` (the
  roadmap) accurate.

## Status

- Done: rules engine, playable board, scoring with KataGo's ownership map
  when both players pass, and three helpers under the chat: "KataGo's move"
  (plays for whichever color is up), "Ask KataGo" (top candidates in the chat,
  clickable to play, once per position), and "Ask Claude" (Claude's analysis
  notes, with KataGo's suggested moves as inline buttons). Computer move
  comments appear in the chat. The game page has a scoreboard card (players,
  captures, komi, who's to move), a scrolling chat, and the board. The app is
  called "Go with Claude".
- Next, in order: the player's own chat messages with a Claude session per
  game; a per-game setting for which color a computer player plays
  automatically; move navigation / undo.
- See `docs/plan.md` for the longer roadmap.

## Stack and commands

Rails 8.1 on Ruby 4, SQLite, Hotwire (Turbo + Stimulus), Slim views
(`slim-rails`, so generators emit `.slim`), importmap, Propshaft,
Solid Queue/Cable (dev uses the async adapters, so jobs run in the server
process), Minitest.

- `bin/setup`, `bin/dev` (http://localhost:3000), `bin/rails test`,
  `bin/rubocop`, `bin/brakeman`
- The owner runs the dev server in their own terminal. To try the app, start
  a temporary server on another port and stop it afterwards (see
  `CLAUDE.local.md`).

## Architecture

- **Rules engine** (`app/models/go/`): plain Ruby, no Rails. `Go::Board` is
  immutable; `play` returns a new board and raises `Go::IllegalMove`. The
  server is the source of truth for legality; the browser only renders.
- **Coordinates**: GTP style everywhere (columns `A`–`T` skipping `I`, row 1
  at the bottom, `pass`). KataGo uses the same notation.
- **Games** store moves; positions are rebuilt by replaying them. `board_size`
  is a column; don't hardcode 9 outside defaults.
- **Styling is Pico CSS** (v2, MIT), vendored as
  `vendor/stylesheets/pico.min.css` (no build step) and linked before the
  app's own CSS, so markup stays mostly plain HTML elements. Our CSS
  (`app/assets/stylesheets/game.css`) adds the board and layout; the board's
  intersections are buttons, so it resets Pico's button styling for
  `.board .point`. Use Pico's variables (`--pico-muted-color`, etc.) rather
  than hard-coded colors.
- **Views are Slim**, the owner's preference. Mind inline whitespace: Slim
  adds none between elements, so text after an inline tag needs `|` plus an
  extra space (`|  to play`).
- **Board UI**: a CSS grid with one `button_to` form per intersection. After a
  move the controller redirects back and Turbo morphs the page; computer moves
  arrive via `broadcasts_refreshes` on `Game`. The only JavaScript of our own
  is the `refresh` Stimulus controller: a stuck turn or count times out
  without a write, so nothing is broadcast, and the page refreshes itself at
  `Game#wait_ends_at`.
  The human's own moves live with the board (click a point; Pass sits under
  the board, where move navigation will go too); KataGo's move and Ask Claude
  sit under the chat.
- **Chat** (`games/_chat`): `Game#chat_entries` merges computer move
  comments and `Message`s in game order. The log scrolls with no JavaScript:
  it's `flex-direction: column-reverse` with the newest entry first in the
  markup, so browsers start it scrolled to the bottom.
- **Game page layout** is a two-row grid: board | scoreboard card and chat, then
  Pass | KataGo's move and Ask Claude. The panel is exactly as tall as the
  board (`contain: size` keeps the chat from growing the row), so the board
  and chat end together and the button rows line up. Narrow screens stack
  board, Pass, panel, buttons, and the chat gets a max height.
- **Computer players**: `Game#request_move!(player)` → `ComputerMoveJob` →
  `Claude::MovePicker` or `KataGo::MovePicker`, which call `Game#play!`.
  `moves.player` records who played each move (`human`, `claude`, `katago`).
  The UI only offers KataGo's move; Claude's move is still supported in code.
- **Ask KataGo**: `Game#post_katago_candidates!` posts a `Message` (role
  `katago`) with KataGo's top 5 candidates in `messages.data`, restated for
  the player to move by `KataGo::Candidates` (Claude's prompts use the same
  helper). It runs in the request (about a second, or instant from
  the saved analysis). While the position is unchanged, each candidate in the
  chat is a button that plays it (`Message#current?`); older tables stay as
  plain text.
- **Ask Claude**: `Game#request_advice!` → `ClaudeAdviceJob` →
  `Claude::Advisor`, which posts a `Message` (role `claude`, with the move
  number it refers to, and in `data` the KataGo moves Claude was shown).
  While the position is unchanged, those moves are inline buttons in the
  answer (`message_body_with_moves`); other coordinates stay text. Claude
  answers once per position (`Game#claude_advice_entry`; the button disables
  and the Advisor won't call Claude again). Answers are marked
  `"kind" => "advice"` in `data` (`Message#advice?`), so Claude's chat
  replies at the same move won't count as the answer. There's no unique index, unlike
  Ask KataGo, because Claude's future chat replies will share move numbers. It holds the same turn lock as a computer move so
  the position can't change under the answer. `Claude::Position` builds the
  position description (board, moves, KataGo's candidates) shared by every
  Claude prompt.
- **Scoring**: two passes in a row set the game to `scoring` and queue
  `ScoreGameJob` → `KataGo::Scorer`. KataGo's ownership map decides which
  stones are dead; `Go::Score` counts under Japanese rules using
  `Go::TerritoryScoring` (a port of goscorer, with seki and false-eye
  detection). The result and a breakdown (territory, prisoners, dead stones)
  are stored in `games.score` (JSON) and drawn on the final board. If scoring
  fails or gets stuck, the game is `scoreable?` and shows a "Count the score"
  button.
- **Crosschecks** (`lib/crosscheck/`, local only, not in CI):
  `bin/rails crosscheck:rules` compares our legal moves with GNU Go's on
  random games; `GOSCORER=path/to/goscorer.py bin/rails crosscheck:scoring`
  compares `Go::TerritoryScoring` with the original Python. Run them after
  touching `app/models/go/`.
- **KataGo runs as one long-lived process** (`KataGo::Server`), started on
  first use and shared by all threads; `KataGo::Engine` builds queries and
  sends them there. It restarts if KataGo dies, a query times out, or the
  command changes, and stops on code reload and at exit. Writes use their own
  lock so the reader thread can always drain KataGo's output (sharing one
  lock deadlocked on large batches), and only the process that started
  KataGo may stop it (a forked worker must not kill its parent's).
- **External programs** run through `Subprocess.run` (`lib/subprocess.rb`):
  input on stdin, a timeout that kills the process group, never a shell.
- **Tests** use `test/support/fake_claude.rb` and `fake_katago.rb` in place of
  the real programs (`with_fake_claude` / `with_fake_katago`), so CI needs
  neither installed.

## Decisions and why

- **Claude via the CLI, not the API or Agent SDK.** The owner's subscription
  only works through Claude Code; the Agent SDK is TypeScript/Python only and
  built for tool-using agents. Everything goes through `Claude::Cli`, so
  switching to an API key and the `anthropic` gem later is a one-file change.
- **Claude is locked down per call**: `--tools ""`, no MCP or slash commands,
  no session persistence, run from `tmp/claude/` so it never sees this repo.
  The reply format is enforced with `--json-schema` (checked by the CLI)
  rather than a custom tool.
- **Prompts are rebuilt from the database each time** instead of resuming a
  CLI session, so we control exactly what Claude sees. This is the basis for
  adding game context and past games later.
- **Claude sees KataGo's analysis but isn't told what to do with it.** The
  move prompt includes KataGo's top 5 candidates (win rate, score lead,
  likely continuation, restated for the player to move) as plain context; if
  KataGo fails, Claude plays without it. On 13 test positions (judged by a
  400-visit KataGo search), Claude with the analysis played KataGo's #1 every
  time, at default and at low effort, losing ~0 points; without it, Claude
  matched KataGo's #1 5 times, lost 2.7 points per move on average (worst
  9.8), and took ~12s per move. So Claude adds explanation, not strength:
  "Claude's move" is KataGo's move plus commentary.
- **Ask Claude reads like analysis notes, not commentary.** Its system
  prompt asks for concrete groups, weaknesses, and candidate moves with
  coordinates and continuations, and rules out characterizing the game ("a
  tough spot") and general advice or encouragement, which added little.
- **One KataGo search per position** (`Game#katago_analysis`): the latest
  analysis is saved in `games.analysis` with its move count and visits, so
  "Ask Claude" followed by "KataGo's move" searches once, and KataGo plays the
  candidate Claude was shown (KataGo's nnRandomize could otherwise reorder
  close moves). It's a column, not Rails.cache, because the cache is off in
  development by default.
- **Where a Claude move's ~3.5s goes** (measured): KataGo analysis ~0.3–0.7s,
  starting the `claude` CLI ~0.8s, then the API: ~2.4s to the first token
  (about 7k mostly uncached prompt tokens, including the CLI's own setup,
  plus thinking) and the reply. The CLI also makes a small parallel Haiku
  call titling the session (`generate_session_title`). `--effort low`
  (`CLAUDE_EFFORT=low`) saved about 1s per move and still picked KataGo's #1.
  `claude_calls.api_duration_ms` records the API's share.
- **One long-lived `claude` process would be one growing conversation**
  (`--input-format stream-json` keeps context between messages: it recalled
  an earlier message, and turns took ~1s with the history cached). That
  doesn't fit stateless move prompts, but a session per game could suit the
  chat panel.
- **Illegal Claude moves**: sent back with the reason, 3 attempts in all, then
  the turn fails with a message. Claude never passes unless it chose to: an
  automatic pass could end the game. Transport errors (overloaded, timeout)
  are not retried automatically; every turn starts with a click.
- **Runaway protection** is layered rather than one clever limiter: one
  computer turn per game, at most 3 Claude calls per turn, a per-call timeout
  and `--max-budget-usd`, and an hourly cap (300) counted from the
  `claude_calls` log. A call is logged *before* it runs, so in-flight calls
  count. 300/hour allows a brisk game plus chat; a serial runaway is capped by
  call latency (~5s) anyway.
- **Turn lock**: claiming a turn is a compare-and-swap on `thinking_since`
  (`UPDATE … WHERE thinking_since = <value we read>`), so double clicks can't
  start two turns. A lock expires after the picker's `max_duration` (derived
  from its timeout settings) in case the server died mid-turn.
- **KataGo via `katago analysis`** (one JSON query in, one answer out), not
  GTP: it's stateless like our Claude prompts. Japanese rules, because they
  use simple ko and forbid suicide like our engine, so KataGo's moves are
  always legal for us. Claude's prompt states the same rules.
- **Komi defaults to 6.5**, the standard for Japanese (territory) scoring; a
  half point rules out ties. Komi must be a multiple of 0.5 (KataGo rejects
  anything else).
- **A long-lived KataGo process and 100 visits per move**: a new process
  per query cost ~0.9s (startup plus GPU warm-up) on top of the search, so
  moves took ~2.5s. Keeping KataGo running and searching 100 visits (still far
  beyond human strength on 9×9) brings moves to ~0.4–1s; the first move after
  boot or a code reload pays the ~0.9s once. Scoring uses 400 visits, since
  it happens once and its accuracy matters more. Search is GPU-bound, so more
  threads don't help.
- **Scoring counts the position ourselves** instead of using KataGo's
  `scoreLead`, so the breakdown and the board markings agree with the result.
  KataGo only decides life and death: a stone is dead when ownership is at
  least 0.5 the other way. Territory comes from `Go::TerritoryScoring`, a
  line-by-line Ruby port of lightvector's goscorer (MIT), because Japanese
  counting has rules ownership alone gets wrong: eyes in seki and false eyes
  aren't territory. The port kept the original's structure so it can be
  diffed against it; it matched on every field of every point in 300 random
  positions. KataGo's ownership list starts at the top-left corner (verified
  with a lopsided position).
- **GNU Go, not KataGo, is the rules referee.** Given move lists, KataGo
  accepted every ko recapture and about a sixth of the suicides we reject
  (its analysis and GTP interfaces are lenient about loaded positions), so it
  can't judge legality. GNU Go's
  defaults match our rules (simple ko, no suicide) and `all_legal` lists every
  legal move, so the crosscheck compares whole legal-move sets. It found no
  differences in 100 random games (~8,700 positions) and does catch a broken
  ko or suicide rule. Rule test cases from Sabaki's go-board (MIT) are in
  `test/models/go/board_sabaki_test.rb`.
- **Scoring runs in a job, not under the turn lock**: the game's status
  (`playing` → `scoring` → `finished`) already blocks moves, and a stuck
  `scoring` state becomes retryable after a minute. The minute counts from
  `games.scoring_since`, not `updated_at`: chat messages touch the game,
  which would keep pushing the retry back.
- **A Stimulus timer, not `<meta http-equiv="refresh">`, refreshes the page
  when a wait times out.** Tested in Chrome: removing a refresh tag doesn't
  cancel it, so after a normal turn (Turbo morphs the tag away) the page
  would still reload fully later, even after navigating elsewhere, and would
  wipe anything typed. The controller's timer stops on `disconnect`, and its
  refresh is a Turbo morph.
- **Settings use bang readers** (`config.x.claude.max_calls_per_hour!`) so a
  missing setting raises a clear `KeyError` instead of a `nil` comparison.
  Initializers only load at boot; a stale server was the cause once.
- **Own rules engine, no gem**: the Ruby Go gems are unmaintained, and this is
  the code most worth being able to read.
