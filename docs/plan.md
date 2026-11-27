# Roadmap

Current status and the reasons behind past decisions are in `CLAUDE.md`.

## Done

1. Rails 8 app, Go rules engine (captures, suicide, simple ko), playable
   two-player board.
2. "Claude's move": Claude plays the next move via the Claude Code CLI, with
   retries for illegal moves, a per-game turn lock, and an hourly call limit.
3. "KataGo's move": KataGo plays its top choice via `katago analysis`; both
   computer players share one job, controller, and turn lock.
4. Scoring: after two passes, KataGo's ownership map decides dead stones and
   a Ruby port of goscorer counts under Japanese rules (seki, false eyes); the
   final board shows territory and dead stones.
5. Verification: crosschecks against GNU Go (legal moves) and the original
   goscorer (scoring); Sabaki's rule test cases.
6. Faster KataGo: one long-lived process and 100 visits per move (~0.4–1s).
7. Claude sees KataGo's top candidates in its move prompt (as context only).
8. UI pass with Pico CSS: walnut banner with a stone mark, games table
   (sorted by last played, clickable rows, Go-notation results), restyled
   board, two-row game layout (board | scoreboard and chat, then Pass |
   computer buttons), scrolling chat, light and dark mode.
9. "Ask Claude" replaces "Claude's move": Claude's read on the position,
   posted to the chat (`Message`); the app is now "Go with Claude".
10. "Ask KataGo": top candidates in the chat, clickable to play, once per
    position; the analysis is saved per position and shared with "Ask Claude"
    and "KataGo's move".
11. Claude's answers turn KataGo's suggested moves into inline buttons;
    computer move comments live in the chat.

## Next

1. **Player chat.** A form for the player's own messages, answered by
   Claude with a session per game (one long-lived `claude` process with
   `--input-format stream-json`; see the decisions in `CLAUDE.md`).
2. **Automatic opponent.** A per-game setting for which color Claude or
   KataGo plays; after a human move, request the computer's move
   automatically. No computer-vs-computer autoplay.

## Later (unordered)

- Known issues to address with the features that expose them (from a code
  review):
  - Before player chat: `Game#claude_advice_entry` treats any Claude message
    at the current move as the "Ask Claude" answer; mark advice (e.g. in
    `messages.data`) so chat replies don't disable "Ask Claude".
  - Before player chat: detect stuck scoring with a dedicated
    `scoring_since` column. Chat messages touch `games.updated_at`, which
    `scoreable?` and `request_score!` rely on today.
  - Before undo: saved analysis, "Ask KataGo" entries (and their unique
    index), and clickable moves are keyed on the move count. After an undo
    and a different move they'd refer to the wrong position. Key them on the
    position (e.g. the last move's id) or clear them on undo.
  - Before handicap: `Game#next_color` and `GamesHelper#move_color` assume
    black moves first, and KataGo queries send no `initialStones`.
  - The page doesn't refresh by itself when a stuck turn or scoring times
    out (nothing is written, so nothing is broadcast); a reload shows it.
  - Small cleanups: one shared helper for KataGo's candidates (now in both
    `Game#post_katago_candidates!` and `Claude::Position`), one
    `format_points`, and a moves counter cache for the games list.
- (Should do) Start KataGo in the background when the Rails server boots,
  so the first KataGo move doesn't pay the ~0.9s startup (it then runs
  whenever the server does)
- Move navigation buttons (|< < > >|): during play they take moves back
  (undo, as a learning aid); after the game they only replay. Needs some
  rework: today the game is just its move list, and an undo would mean
  deleting moves (and their comments, scores, and turn state) cleanly
- Hints and an evaluation bar for the human player (KataGo)
- A KataGo network/strength setting per game, including the Human SL network
  (plays like a human of a chosen rank, e.g. 5 kyu; separate download)
- Stronger networks (kata1 b28c512 / b40c768) for 13×13 and 19×19, where
  their extra strength shows; they're ~2–4× slower than b18
- SGF export/import; including past games in Claude's context
- Undo, resign, handicap and komi options; 13×13 and 19×19 in the UI
- Streaming chat replies (`claude -p --output-format stream-json`)
- Switching Claude to an API key (`anthropic` gem) if the app is ever deployed
- Nicer board (SVG, or a JS board like WGo.js/Shudan via Stimulus)
