# go-with-kata

"Go with Kata" (`ApplicationHelper::APP_NAME`): a small personal web app for
playing Go in the browser against KataGo, with Claude in a chat beside the
board to talk the position through. Runs locally. Claude is reached through
the Claude Code CLI using the owner's subscription; KataGo runs as a local
program.

## Rules for Claude in this repo

- **Git is read-only for Claude; the owner does all version control.** Read
  commands (status, diff, log, show, blame, …) are allowed; anything that
  writes history or the working tree (commit, push, merge, rebase, reset,
  stash, checkout, …) is denied, other git commands ask first, and `gh` is
  denied. See `.claude/settings.json` (local, not committed).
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
  changes, update its entry rather than adding a contradicting one. Don't
  repeat what a code comment already says; point to the code instead.
- **`CLAUDE.local.md`** (gitignored): anything specific to the owner's machine
  or personal workflow: local paths, installed versions, timings measured
  here, how to drive the app from Claude's shell, troubleshooting notes.
- Also keep `README.md` (setup and configuration) and `docs/plan.md` (the
  roadmap) accurate.

## Status

- V1 is usable: rules engine; 9×9, 13×13 and 19×19 with handicap and komi;
  KataGo for either color or both, at full strength or human-like (1d, 10k),
  switchable from the player cards; scoring with KataGo's ownership map;
  resign; playback; SGF export; touch-friendly board. Under the chat:
  "KataGo's move", "Ask KataGo" (top candidates, clickable), "Ask Claude"
  (analysis notes, once per position) and the player's own chat with
  Claude, which streams in. There's no undo, by decision.
- Next: chat follow-ups (history size, chatting after the game).
- See `docs/plan.md` for the longer roadmap.

## Stack and commands

Rails 8.1 on Ruby 4, SQLite, Hotwire (Turbo + Stimulus), Slim views
(`slim-rails`, so generators emit `.slim`), importmap, Propshaft, Minitest.
Development uses the async Active Job and Action Cable adapters, so jobs run
in the server process. The Solid Queue/Cache/Cable gems and `production.rb`
are Rails's defaults, kept for hosting later; nothing here uses them yet.

- `bin/setup`, `bin/dev` (http://localhost:3000), `bin/rails test`,
  `bin/rubocop`, `bin/brakeman`, `bin/ci` (all of the checks). GitHub Actions
  runs the same checks (`.github/workflows/ci.yml`).
- MIT licensed (`LICENSE`); the vendored and ported code keeps its own MIT
  notices in the files.
- `bin/phone` serves the app to devices on the same Wi-Fi at
  http://kata-go.local: it publishes that name over Bonjour with macOS's
  `dns-sd` while the server runs, on port 80. `.localhost` names can't work
  for this: they always mean the device itself.
- The owner runs the dev server in their own terminal. To try the app, start
  a temporary server on another port and stop it afterwards (see
  `CLAUDE.local.md`).

## Architecture

- **Rules engine** (`app/models/go/`): plain Ruby, no Rails. `Go::Board` is
  immutable; `play` returns a new board and raises `Go::IllegalMove`. The
  server is the source of truth for legality; the browser only renders.
  `Game::NotAllowed` is the other refusal: the game is over, someone else is
  thinking, it's not your turn.
- **Coordinates**: GTP style everywhere (columns `A`–`T` skipping `I`, row 1
  at the bottom, `pass`), as KataGo uses. SGF and KataGo's ownership and
  policy lists count rows from the top.
- **Games** store moves; positions are rebuilt by replaying them
  (`Game#board_after`). `board_size` is a column; don't hardcode 9.
- **Handicap**: fixed placement (`Go::Handicap`) as the starting position;
  white moves first, so a move's color comes from `Game#color_of_move`, never
  from its parity alone. KataGo gets the stones as `initialStones`.
- **Who plays each color**: `games.black_player` / `white_player`: `human`,
  `katago`, or a human-like KataGo (`katago_1d`, `katago_10k`; ranks in
  `KataGo::MovePicker::HUMAN_RANKS`, offered only when the human SL model is
  installed). `moves.player` records who played each move; old games also
  have moves by `claude`, with a `comment` (shown only in the SGF export).
- **Turns**: `Game#request_move!` → `ComputerMoveJob` → `KataGo::MovePicker`
  → `Game#play!`. `Game#continue!` starts KataGo's turn whenever it plays the
  color to move (after any move, a seat change, or a Claude answer). It
  pauses (`AUTOPLAY_PAUSE`) only between two KataGo seats' moves, so
  KataGo-vs-KataGo can be followed. The turn jobs share
  `ApplicationJob#take_turn`, which always releases the lock.
- **Claude** (`app/models/claude/`): `Claude::Chat` writes every answer:
  `reply_to!` for the player's message, `advise!` for Ask Claude. Both go
  through `ClaudeReplyJob` holding the turn lock as `claude`, build the
  prompt from `Claude::Conversation` (the chat so far, last 20) and
  `Claude::Position` (rules, the last 30 moves, a diagram, KataGo's
  ownership estimate as a second diagram with the stones it expects to be
  captured, its verdict on the position, and its top 5),
  and stream: the message is created at the first text (touching the game,
  so pages refresh), then rewritten every 0.2s with `update_columns` and a
  replace broadcast of `games/_message`. `Claude::Cli#stream` is the only
  place that runs the CLI. Answers record the KataGo moves Claude was shown
  (`data["katago_moves"]`), which become inline buttons while the position
  is unchanged.
- **Chat log** (`games/_chat`): the game's `Message`s, which are in game
  order (each is created at the current move). KataGo's moves aren't listed:
  the board shows them, and each move's evaluation (`moves.evaluation`)
  goes into the SGF export. Model text is always escaped plain text
  (`plain_text`), never sanitized HTML: the sanitizer reads "x<y" as a tag.
  The log is `column-reverse` (newest first in the markup) so it starts
  scrolled to the bottom; the `chat` controller keeps the reader's place.
- **Board UI**: a CSS grid of one-button forms (`button_to`). After a move
  the controller redirects and Turbo morphs the page; KataGo's moves arrive
  via `broadcasts_refreshes`. Stimulus controllers are small: `board`
  (tap-to-pick on touch screens, and the stone preview when pointing at a
  move button in the chat, marked `data-board-preview`), `chat`, `message-form`, `playback`,
  `refresh`, `theme`.
- **Layout**: `.game` is a two-row grid (board | scoreboard and chat, then
  the buttons under each) and a size container: the board's cells come from
  its width (`cqi`) less the panel's minimum. The panel is as tall as the
  board (`contain: size`). Narrow screens stack scoreboard, board, buttons,
  chat: the panel is `display: contents` there, so its two parts become grid
  items. The row under the board is a size container, so its buttons never
  widen the board's column (they once pushed the page wider than the
  screen). Spare room widens the playback arrows from narrow to square
  before spacing the parts out; container queries move playback to its own
  line when even narrow arrows don't fit. See the comments in `game.css`.
- **Styling is Pico CSS** (v2), vendored in `vendor/stylesheets/` and linked
  before `game.css`, so markup stays mostly plain HTML. Use Pico's variables
  rather than hard-coded colors. Views are Slim: Slim adds no whitespace
  between inline elements, so text after an inline tag needs `|` plus an
  extra space (`|  to play`).
- **Scoring**: two passes → `scoring` → `ScoreGameJob` → `KataGo::Scorer`
  (ownership decides dead stones) → `Go::Score` (Japanese counting with
  `Go::TerritoryScoring`, a port of goscorer). Stored in `games.score`.
- **KataGo runs as one long-lived process** (`KataGo::Server`), shared by all
  threads, restarted if it dies, times out, or the command changes.
  `KataGo::Engine` builds the queries. Only the process that started KataGo
  may stop it (a forked worker must not kill its parent's).
- **External programs** run through `Subprocess.run` (`lib/subprocess.rb`):
  input on stdin, a timeout that kills the process group, never a shell.
- **Tests** use `test/support/fake_claude.rb` and `fake_katago.rb` in place of
  the real programs (`with_fake_claude` / `with_fake_katago`), so CI needs
  neither installed. `tmp/measure/` holds ad hoc measurement scripts
  (gitignored) that call the real programs.
- **Crosschecks** (`lib/crosscheck/`, local only): `bin/rails
  crosscheck:rules` compares legal moves with GNU Go's;
  `GOSCORER=path/to/goscorer.py bin/rails crosscheck:scoring` compares
  scoring with the original Python. Run them after touching `app/models/go/`.

## Decisions and why

### Claude

- **Through the CLI, not the API or Agent SDK.** The owner's subscription
  only works through Claude Code; the Agent SDK is TypeScript/Python only.
  Everything goes through `Claude::Cli`, so switching to an API key later is
  a one-file change.
- **Each call is locked down**: no tools, MCP, slash commands, session
  persistence, or the owner's own settings (`--setting-sources project`).
- **The CLI runs outside the repo** (a directory under `Dir.tmpdir`). It
  reads every `CLAUDE.md` from its working directory upward, so running it
  from `tmp/claude` added this file and `CLAUDE.local.md` (~15k tokens) to
  every prompt: a trivial call measured 16,098 prompt tokens there and 653
  outside. This went unnoticed for most of the project.
- **Prompts are rebuilt from the database for every call** instead of
  resuming a CLI session or keeping a `claude` process per game. A
  long-lived process answered in ~1s with the history cached, but would need
  idle shutdown, loses the conversation on restart, and drifts from what the
  database says.
- **Claude doesn't play.** With KataGo's analysis in its prompt, Claude
  played KataGo's #1 on all 13 test positions; without it, it matched KataGo
  5 times and lost 2.7 points per move on average. Its moves were KataGo's
  plus commentary, so "Claude's move" was removed; Claude explains instead.
  Claude sees KataGo's candidates as plain context, not instructions.
- **Low effort, plain streamed text, for every answer** (`CLAUDE_CHAT_EFFORT`,
  default `low`; not `CLAUDE_EFFORT`, which Claude Code sets in the shells it
  runs, so it silently overrode the app's setting there). Chat, 3 questions: Opus at default effort thought 12–16s
  before writing and took 18–25s; at low effort 6–10s and 15–18s, reading as
  well. Sonnet was erratic and confused colors. Ask Claude on one position:
  11.1s at medium effort with a JSON schema, 6.4s at low effort streamed
  (first words at 3.5s), equally concrete. After the CLAUDE.md fix above:
  Ask Claude 8.9s, a chat reply 5.6s, ~$0.02 each (from ~$0.15), when the
  prompts asked for under 100 words. The owner wanted more explanation, so
  the prompts now ask for the reasoning and "the room the question needs":
  a test reply ran 260 words in 16s, $0.03 (writing runs ~25–30 words/s,
  and it streams). Replies are capped at `Message::MAX_LENGTH` (6000).
- **Opus 5.5 at low effort, not Fable 5.2.** On 6 chat questions Fable read
  tactics more deeply, but took 2–4x as long (up to 72s at high effort),
  cost 2–6x as much, and confidently called a move "the biggest mistake"
  that KataGo rated best; Opus was better calibrated there. `CLAUDE_MODEL=fable`
  switches it for an experiment.
- **Ask Claude reads like analysis notes**: concrete groups, weaknesses and
  candidate moves; no characterizing the game ("a tough spot") or general
  encouragement, which added little. Once per position
  (`Game#claude_advice_entry`); answers are marked `"kind" => "advice"` so
  chat replies at the same move don't count.
- **Runaway protection is layered**: one turn per game (the lock), a
  per-call timeout and `--max-budget-usd`, and an hourly cap (300) counted
  from the `claude_calls` log, written *before* each call so in-flight calls
  count. Failures aren't retried automatically; every Claude call starts
  with a click.

### Turns and concurrency

- **Turn lock**: claiming a turn is a compare-and-swap on `thinking_since`,
  so double clicks can't start two turns. A lock expires after
  `Game.max_turn_duration` in case the server died mid-turn, and a job
  releases it only if it's still the one it claimed.
- **Moves re-check the game under a lock.** `play!` and `resign!` run in
  `with_lock`, which reloads the game in a write transaction (Rails opens
  SQLite transactions as IMMEDIATE), so a stale copy can't add a move to a
  game that just ended. KataGo's move carries the move number it was chosen
  for, so a late job can't play it on a changed position.
- **A Stimulus timer, not `<meta http-equiv="refresh">`, refreshes the page
  when a wait times out** (nothing is written then, so nothing broadcasts).
  In Chrome, removing a refresh tag doesn't cancel it, so the page would
  reload later anyway and wipe anything typed.
- **Refresh morphing is set with `turbo_refresh_method_tag` in the layout,
  not `turbo_refreshes_with`**, which adds to `content_for(:head)` after the
  layout has printed it: for a long time every refresh was a full replace.
  A test checks the meta tags.
- **Autoplay stops after 2 × board points moves**: with simple ko, two
  KataGos could repeat a triple ko forever.
- **Scoring runs in a job, not under the turn lock**; the status blocks
  moves. A stuck count becomes retryable after a minute counted from
  `games.scoring_since`, not `updated_at`, which chat messages keep touching.

### KataGo

- **`katago analysis`** (JSON in, JSON out), not GTP: stateless like the
  Claude prompts. Japanese rules, which use simple ko and forbid suicide
  like our engine, so KataGo's moves are always legal for us.
- **One long-lived process**: a process per query cost ~0.9s (startup and
  GPU warm-up). Moves now take ~0.4–1s; the first after boot pays once.
- **Visits**: 100 per move (far beyond human strength); 400 for the analysis
  shown to the player and Claude on 19×19 (`analysis_visits`), where 100
  spread too thin across candidates; 400 for scoring. 19×19 costs no more
  KataGo time than 9×9 (measured), probably because the net evaluates at
  19×19 whatever the board. Search is GPU-bound; more threads don't help.
- **One search per position** (`Game#katago_analysis`, saved in
  `games.analysis` with its move count and visits), so Ask Claude followed by
  KataGo's move searches once and KataGo plays the candidate Claude was
  shown (nnRandomize could otherwise reorder close moves). A column, not
  Rails.cache, which is off in development.
- **Claude sees KataGo's ownership estimate.** Without it, every model
  misjudged life and death: asked "is my group at the top safe?", Opus and
  Fable both called game 28's C9 stone unsafe and not worth much, though
  ownership gave Black 0.82 there (Black is expected to defend it) and
  rated White's H4/H5 dead. With the ownership diagram and the
  expected-captures list, Opus called C9 the key point to defend now and
  H4/H5 expected captures. Every saved search asks for ownership (no
  measurable extra time); `KataGo::Ownership` is shared with scoring, so
  "expected to be captured" uses scoring's dead-stone threshold.
- **Ask KataGo shows visits, and the whole position's verdict** (`rootInfo`,
  as `messages.data["position"]`), so the numbers can be weighed: KataGo
  orders candidates by its own selection value, not by score, and with
  ~100 visits each, gaps of a few tenths are noise. Claude's prompt gets the
  same overall line. Left out: `scoreStdev` (~±14 points even in calm
  positions; it's the spread of self-play results, not the estimate's
  uncertainty, and reads as alarming), `lcb` and `utility` (internal), and
  `prior` (the network's instinct before searching; interesting for
  learning, but one more column).
- **Human-like KataGo follows KataGo's recipe** (Analysis_Engine.md): the
  human SL model alongside the normal one, `humanSLProfile` per query, and
  the move drawn at random in proportion to `humanPolicy` (sampling is what
  imitates the rank). KataGo's own search decides when to pass, since the
  human model passes too early. The model lives in `storage/katago/`, not
  next to Homebrew's models, which `brew upgrade` replaces. A bad
  `KATAGO_HUMAN_MODEL` only turns off those players: KataGo won't start at
  all with a missing `-human-model` file.
- **Scoring counts the position ourselves** rather than using KataGo's
  `scoreLead`, so the breakdown and the board markings agree. A stone is dead
  when ownership is at least 0.5 the other way. Territory comes from a
  line-by-line port of lightvector's goscorer (MIT), because Japanese
  counting has rules ownership gets wrong (eyes in seki, false eyes); it
  matched the original on every point of 300 random positions.
- **GNU Go, not KataGo, is the rules referee.** KataGo accepted every ko
  recapture and a sixth of the suicides we reject. GNU Go's defaults match
  our rules, and the crosscheck found no differences in ~8,700 positions.
  Sabaki's rule test cases are in `test/models/go/board_sabaki_test.rb`.

### Game rules and UI

- **No undo** (the owner's decision): a game is its move list and only
  grows; playback covers looking back. Saved analysis, Ask KataGo entries
  and clickable moves are keyed on the move count and rely on this.
- **Komi defaults to 6.5**, or 0.5 with a handicap; it must be a multiple of
  0.5 within ±400 (KataGo rejects anything else).
- **Touch screens pick, then play**: a 19×19 board on a phone has ~18px
  points, so a first tap shows the stone and a second plays it.
- **The New game dialog and the KataGo players' menu need no JavaScript**:
  command attributes (`commandfor`) and a popover placed by CSS anchor
  positioning. Both carry gotchas noted in their partials.
- **Browser minimums** are Rails's `allow_browser :modern` (Safari 17.2+).
  Stricter minimums for the dialog's command attributes turned away Firefox
  on a current iPhone (iOS browsers identify as themselves). Without them
  (Safari 17–26.1), the New game button does nothing.
- **The light/dark choice is a cookie** rendered as `<html data-theme>`, so
  pages don't flash; the `theme` controller switches it in place.
- **Settings use bang readers** (`config.x.claude.timeout!`) so a missing
  setting raises a clear `KeyError`. Initializers only load at boot; a stale
  server was the cause of a confusing bug once.
- **Own rules engine, no gem**: the Ruby Go gems are unmaintained, and this is
  the code most worth being able to read.
