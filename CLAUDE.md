# go-server

A small personal web app for playing Go against computer opponents (Claude and
KataGo) in the browser, with a chat panel planned beside the board. Runs
locally. Claude is reached through the Claude Code CLI using the owner's
subscription; KataGo runs as a local program.

## Rules for Claude in this repo

- **Git is read-only for Claude; the owner does all version control.** Read
  commands (status, diff, log, show, blame, …) are allowed; anything that
  writes history or the working tree (commit, push, merge, rebase, reset,
  stash, checkout, …) is denied, other git commands ask first, and `gh` is
  denied. See `.claude/settings.json`.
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
  called "Go with Kata" for now (`ApplicationHelper::APP_NAME`). New games are set up in a dialog (who plays each
  color, 9×9, 13×13 or 19×19, handicap, komi); KataGo can play either color or both,
  at full strength or as a human-like 1d or 10k, switchable during the game
  from the player cards; players can resign.
  The player can also chat with Claude about the game (a form under the
  chat).
  Playback buttons under the board (and the arrow keys) show any earlier
  position without changing the game; there's no undo, by decision.
- Next: chat follow-ups (history size, chatting after the game).
- See `docs/plan.md` for the longer roadmap.

## Stack and commands

Rails 8.1 on Ruby 4, SQLite, Hotwire (Turbo + Stimulus), Slim views
(`slim-rails`, so generators emit `.slim`), importmap, Propshaft,
Solid Queue/Cable (dev uses the async adapters, so jobs run in the server
process), Minitest.

- `bin/phone` serves the app to devices on the same Wi-Fi at
  http://kata-go.local: it publishes that name over Bonjour with macOS's
  `dns-sd` while the server runs, on port 80 (macOS lets ordinary programs
  use it). `.localhost` names can't work for this: they always mean the
  device itself. The name is in `config.hosts` for development.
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
- **Handicap**: fixed placement (`Go::Handicap`, traditional order) as the
  starting position; white moves first, so a move's color comes from
  `Game#color_of_move`, never from its parity alone. KataGo gets the stones
  as `initialStones` with `initialPlayer`; Claude's prompt lists them. Komi
  left blank defaults to 6.5, or 0.5 with a handicap.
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
  arrive via `broadcasts_refreshes` on `Game`. Our own JavaScript is small
  Stimulus controllers: `theme` (the light/dark toggle), `refresh` (a stuck
  turn or count times out without a write, so nothing is broadcast, and the
  page refreshes itself at `Game#wait_ends_at`), `chat` (below), and
  `board`: on touch screens (`pointer: coarse`) a first tap only picks a
  point (a translucent stone with a ring) and a second tap on it plays,
  since a 19×19 board on a phone has ~18px points; a mouse plays at once.
  The pick is kept in the controller and re-applied after refresh morphs.
  The human's own moves live with the board (click a point; Pass and Resign
  sit under the board, with playback and Export); KataGo's move and
  Ask Claude sit under the chat. The board and Pass are disabled while it's
  KataGo's turn.
- **Chat** (`games/_chat`): `Game#chat_entries` merges computer moves and
  `Message`s in game order. Model text (Claude's answers and move comments)
  is always escaped plain text (`plain_text`), never sanitized HTML: the
  sanitizer reads "x<y" as a tag and drops the rest. The log is
  `flex-direction: column-reverse` with the newest entry first in the markup,
  so browsers start it scrolled to the bottom. The `chat` controller keeps
  the reader's place when a refresh adds computer moves, and scrolls to the
  bottom for a new `Message` (Ask KataGo/Claude answers come from a click) or
  if the reader was already there. Entries have `dom_id`s so the morph
  matches them.
- **KataGo's moves** store its evaluation (`moves.evaluation`: win rate and
  score lead, black's side, as KataGo reports) instead of a sentence;
  `Move#standing` restates it for the leader and the chat shows it on the
  move's line like the games list ("○ +1.3 62%").
- **Game page layout** is a two-row grid: board | scoreboard card and chat, then
  Pass | KataGo's move and Ask Claude. The panel is exactly as tall as the
  board (`contain: size` keeps the chat from growing the row), so the board
  and chat end together and the button rows line up. Narrow screens stack
  board, Pass, panel, buttons, and the chat gets a max height. `.game` is a
  size container: board cells are sized from its width (`cqi`) less the
  panel's minimum (`--panel-min`, wide enough for both player cards), so a
  13×13 board never pushes the panel off the page. The panel takes the rest
  of the row (`1fr`), so the chat ends level with the banner's New game
  button.
- **Computer players**: `Game#request_move!(player)` → `ComputerMoveJob` →
  `Claude::MovePicker` or `KataGo::MovePicker`, which call `Game#play!`.
  `moves.player` records who played each move (`human`, `claude`, `katago`).
  The UI only offers KataGo's move; Claude's move is still supported in code.
- **Who plays each color**: `games.black_player` / `white_player`: `human`,
  `katago`, or a human-like KataGo (`katago_1d`, `katago_10k`; ranks in
  `KataGo::MovePicker::HUMAN_RANKS`). Claude isn't offered, since its moves
  are KataGo's anyway. Each card has a "You | KataGo" switch; while a KataGo
  plays the color, its "KataGo" half opens a menu ("Full strength", "Plays
  like 10k", …) with no JavaScript: a popover (`popovertarget`), placed by
  CSS anchor positioning, whose choices are `button_to` forms. The menu's id
  includes the current player, so after a choice the morph replaces it
  (closing it) rather than updating it in place, which would leave it open.
  Pico redefines `--pico-color` on buttons, so the menu captures the text
  color in its own variable. Human-like players are offered only when the
  human SL model is installed (`config.x.katago.human_model`).
  `Game#continue!` starts KataGo's turn when it plays the color to move; it's
  called after a human move, after a computer move, and when the players
  or game change. It pauses (`AUTOPLAY_PAUSE`) only between two KataGo
  seats' moves, so KataGo-vs-KataGo can be followed; a human, or a move
  played for a human's color with "KataGo's move", gets an answer at once.
  Switching a color back to "You" stops autoplay after the move in progress.
  Players can't change once the game is over (the finished scoreboard shows
  who played).
- **Player chat**: `Game#chat!` posts a `Message` (role `user`), claims the
  turn lock as `claude_chat` (Ask Claude's is `claude_advice`; both are in
  `Game::CLAUDE_ANSWERS` and expire after one Claude call), and queues
  `ClaudeReplyJob` → `Claude::Chat`. The reply is marked `"kind" => "chat"`
  and `"reply_to"` (the message's id, so a rerun doesn't pay twice), and
  carries `katago_moves` like Ask Claude's, so they become inline buttons.
  `Claude::Conversation` puts the chat so far (the player's messages and
  Claude's answers, the last 20, an arbitrary cap) into both chat and Ask
  Claude prompts. The form shows only while playing (the lock requires it).
  Its field is `data-turbo-permanent` so a refresh doesn't wipe what's being
  typed; the `message-form` controller clears it after sending and ignores
  an empty send (no `required`: the browser's "Please fill out this field"
  was unwelcome). Send (an arrow icon from `ApplicationHelper#icon`) is
  disabled while anyone holds the turn. The player's messages are tinted
  bubbles with no name line (it's visually hidden, for screen readers).
- **Chat replies stream in.** `Claude::Cli#stream` runs the CLI with
  `--output-format stream-json --include-partial-messages` and no schema
  (a plain-text reply needs none), yielding the text as it arrives
  (`Subprocess.run` takes a block for lines). `Claude::Chat` creates the
  reply at the first text (which touches the game, so pages refresh and
  show it), then every 0.2s writes the body with `update_columns` and
  broadcasts a replace of just that message (`Message#broadcast_body`,
  partial `games/_message`) rather than refreshing the page. A reply that
  fails partway is deleted. The CLI's `result` event isn't its last line (a
  session event follows), so it's found by type.
- **Playback**: `games#show?move=12` shows the position after move 12
  (`Game#board_after`); no parameter is the live game. While looking back,
  the board and Pass are disabled, the last-move ring follows the shown
  move, the capture counts are the shown position's, and a counted game's
  territory marks only show on the final position. The step links use
  `data-turbo-action="replace"`: Turbo treats a replace visit to the same
  path as a page refresh, so each step morphs and keeps the scroll, and
  steps don't pile up in the browser's history. A computer move arriving
  meanwhile refreshes the same URL, so the view stays put (the count goes
  up). The `playback` controller maps the arrow keys to the step links,
  except while typing. The row under the board is a three-column grid so
  playback is centered under the board; narrower than 34rem it wraps to
  its own line.
- **No undo** (the owner's decision): a game is its move list and only
  grows; playback covers looking back.
- **Export** (under the board's right corner, during and after the game)
  downloads the game as SGF: `games#show` in the `sgf` format (MIME type
  registered in `config/initializers/mime_types.rb`), built by `Sgf`. SGF
  points count rows from the top, unlike GTP. Handicap stones are `AB` in
  the root; KataGo's evaluations and chat messages become `C` comments on
  the move they follow (move 0's on the root). Checked by loading an
  export into GNU Go, which drew the same board.
- **Resign**: `Game#resign!` for the human's color (the color to move if
  both are human); `games.resigned_by` keeps a resigned game out of
  `scoreable?`, and the games list shows the winner's stone and `+R`.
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
  answer (`message_body_with_moves`); other coordinates stay text. While
  a turn is under way (Claude still writing, KataGo moving) they, and Ask
  KataGo's candidate buttons, show disabled rather than turning into text,
  so a streaming reply has its buttons from the start. Claude
  answers once per position (`Game#claude_advice_entry`; the button disables
  and the Advisor won't call Claude again). Answers are marked
  `"kind" => "advice"` in `data` (`Message#advice?`), so Claude's chat
  replies at the same move won't count as the answer. There's no unique index, unlike
  Ask KataGo, because Claude's future chat replies will share move numbers. It holds the turn lock
  (as `claude_advice`, which expires after one Claude call rather than a
  move's three attempts) so the position can't change under the answer. `Claude::Position` builds the
  position description (board, moves, KataGo's candidates) shared by every
  Claude prompt. It lists only the last 30 moves (with the total): the
  diagram shows the whole position, and a 19×19 game's full list would add
  thousands of tokens.
- **Scoring**: two passes in a row set the game to `scoring` and queue
  `ScoreGameJob` → `KataGo::Scorer`. KataGo's ownership map decides which
  stones are dead; `Go::Score` counts under Japanese rules using
  `Go::TerritoryScoring` (a port of goscorer, with seki and false-eye
  detection). The result and a breakdown (territory, prisoners, dead stones)
  are stored in `games.score` (JSON) and drawn on the final board. If scoring
  fails or gets stuck, the game is `scoreable?` and shows a "Count the score"
  button. After the game the scoreboard keeps its two player cards
  (`games/_player`): "Game over · ○ +2" above them, each card showing who
  played and their total with the breakdown on its muted line, and the
  winner's card highlighted like the player to move during play.
  `Game#winner` / `#winning_margin` serve both this and the games list.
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
  Structured replies (moves, Ask Claude) are enforced with `--json-schema`
  (checked by the CLI) rather than a custom tool; chat replies are plain
  text so they can stream.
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
  development by default. Analysis for the player and Claude uses
  `analysis_visits` by board size (400 on 19×19, 100 otherwise); KataGo's
  own moves ask for `max_visits` (100), so they reuse a bigger saved search
  but never stand in for one.
- **19×19 costs no more KataGo time than 9×9** (measured: 100 visits
  0.7–0.9s, 400 visits 2.5–2.9s, scoring 2–3s), probably because KataGo
  evaluates at 19×19 whatever the board. 100 visits still play far beyond
  human strength there, but spread too thin for the analysis's candidates
  after the first, hence 400 for the analysis. The page renders in ~28ms
  (361 one-button forms, 180KB). The human SL model was trained mostly on
  19×19 human games, so the human-like players may imitate best there.
- **Where a Claude move's ~3.5s goes** (measured): KataGo analysis ~0.3–0.7s,
  starting the `claude` CLI ~0.8s, then the API: ~2.4s to the first token
  (about 7k mostly uncached prompt tokens, including the CLI's own setup,
  plus thinking) and the reply. The CLI also makes a small parallel Haiku
  call titling the session (`generate_session_title`). `--effort low`
  (`CLAUDE_EFFORT=low`) saved about 1s per move and still picked KataGo's #1.
  `claude_calls.api_duration_ms` records the API's share.
- **The chat's "session" is rebuilt from the database for every reply**,
  not one long-lived `claude` process per game. A process
  (`--input-format stream-json`) keeps context between messages and answered
  in ~1s with the history cached, but would need idle shutdown, loses the
  conversation on restart, and lets context drift from what the database
  says. Rebuilding is slower (a real reply took ~12s of Claude time, ~15s
  from Send) but stateless like every other prompt.
- **Chat replies use low effort and stream** (`CLAUDE_CHAT_EFFORT`, default
  `low`). Measured on 3 questions: Opus at default effort spent 12–16s
  thinking before writing anything and 18–25s in all; at low effort 6–10s
  and 15–18s, with answers that read as well; Sonnet was erratic (5–20s) and
  made color and sequence mistakes. Writing runs ~25–30 words/s, so the
  prompt asks for under 100 words. With low effort, the length limit, and
  streaming, an easy question showed its first words ~2.3s after Send.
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
  start two turns. A lock expires after `Game.max_turn_duration` (the
  picker's or `Claude::Advisor`'s `max_duration`, derived from timeouts) in
  case the server died mid-turn. A screen-reader status line that's always
  on the page (`turn_status`) announces turns and the count.
- **Moves and resignations re-check the game under a lock.** `play!` and
  `resign!` run in `with_lock`, which reloads the game inside a write
  transaction (Rails opens SQLite transactions as IMMEDIATE, so writers
  queue), so a request or job holding an older copy can't add a move to a
  game that just ended; two passes switch to counting in the same
  transaction. `continue!` reloads before deciding, so a seat change that
  lands as a turn ends neither stalls the game nor gives KataGo a color the
  player just took back (a change made mid-turn applies from the next turn).
- **KataGo via `katago analysis`** (one JSON query in, one answer out), not
  GTP: it's stateless like our Claude prompts. Japanese rules, because they
  use simple ko and forbid suicide like our engine, so KataGo's moves are
  always legal for us. Claude's prompt states the same rules.
- **Komi defaults to 6.5**, the standard for Japanese (territory) scoring; a
  half point rules out ties. Komi must be a multiple of 0.5 within ±400
  (KataGo rejects anything else; the bound was checked with real queries).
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
- **Autoplay stops after 2 × board points moves.** Japanese rules use
  simple ko, so two KataGos could in principle repeat a triple ko forever;
  real games are far shorter. In a quick test KataGo-vs-KataGo ran at about
  one move per 2s (the 1.5s pause plus the search).
- **The spinner under the buttons is `aria-hidden`, not `aria-busy`** (the
  always-present status line announces turns), so its CSS selects
  `.thinking`, not `[aria-busy]`; keying it on `aria-busy` once hid it.
- **Refresh morphing is set with `turbo_refresh_method_tag` /
  `turbo_refresh_scroll_tag` in the layout, not `turbo_refreshes_with`.** The
  latter adds to `content_for(:head)`, and our layout called it after
  `yield :head`, so for a long time every refresh was a full replace (page
  scroll reset, chat jumped to the bottom). A test checks the meta tags.
- **The New game dialog needs no JavaScript**: the banner button opens it
  with HTML's `commandfor`/`command="show-modal"`, and Pico styles it. It's
  `data-turbo-permanent` so a refresh morph (e.g. KataGo moving) doesn't
  close it mid-edit, which means its form must submit without Turbo
  (`data-turbo=false`): a Turbo visit would carry the open dialog onto the
  new game. `games#new` renders the same form as a page, for invalid input.
  Cancel, Escape, or a click outside closes it (no × button). Opening it
  focuses the title (`autofocus` plus `tabindex="-1"`), so no field shows a
  focus ring; checked in Chrome and Firefox. Without `autofocus`, Firefox
  skips the title and focuses the first button, and `autofocus` on the
  dialog itself didn't work in Chrome. Being permanent, an open tab keeps
  its old dialog markup across Turbo visits until a full reload.
- **The light/dark toggle switches in place.** The choice is a permanent
  `theme` cookie; the layout renders it as `<html data-theme>`, which Pico
  follows (no attribute: the system setting), so later page loads don't
  flash. The banner has two icon buttons, and CSS shows the one that
  switches away from the theme in effect, which only the browser knows when
  it comes from the system. The `theme` Stimulus controller sets the
  attribute and the cookie itself, cross-fading with
  `document.startViewTransition` (skipped for reduced motion); without
  JavaScript the form submits to `ThemesController` instead, not through
  Turbo, which never updates `<html>`'s attributes. Once chosen there's no
  "back to system" option (clear the cookie).
- **Human-like KataGo follows KataGo's own recipe** (Analysis_Engine.md,
  "Human-like play"): the human SL model is loaded alongside the normal one
  (`-human-model`), the query sets `humanSLProfile` (`rank_10k`) with
  `ignorePreRootHistory: false` and `includePolicy`, and the move is drawn
  at random in proportion to `humanPolicy` (sampling, not the top choice, is
  what imitates the rank). KataGo's own search decides when to pass, since
  the human model can pass too early. A human-like move records KataGo's
  evaluation of that move (from the search's `moveInfos`), or none if
  KataGo didn't search it. Moves take about as long as full-strength ones
  (~0.4–2s). "KataGo's move" plays as the KataGo in the seat to move.
- **The human SL model lives in `storage/katago/`** (gitignored), not next
  to the Homebrew models: `/opt/homebrew/share/katago` is a symlink into the
  versioned package, so files added there vanish on `brew upgrade`.
- **Browser minimums** are Rails's `allow_browser :modern` (Safari 17.2+).
  Stricter minimums for the New game dialog's command attributes (Chrome
  135, Firefox 144, Safari 26.2) turned away Firefox on a current iPhone:
  iOS browsers run WebKit but identify as themselves. In browsers without
  command attributes (Safari 17–26.1), the New game button does nothing; a
  small JavaScript fallback would cover them if needed. Anchor positioning
  (the players' menu) and `closedby` degrade acceptably.
- **A bad `KATAGO_HUMAN_MODEL` turns off only the human-like players**:
  KataGo won't start at all with a missing `-human-model` file, so the
  initializer uses the path only if the file exists, and warns otherwise.
- **Settings use bang readers** (`config.x.claude.max_calls_per_hour!`) so a
  missing setting raises a clear `KeyError` instead of a `nil` comparison.
  Initializers only load at boot; a stale server was the cause once.
- **Own rules engine, no gem**: the Ruby Go gems are unmaintained, and this is
  the code most worth being able to read.
