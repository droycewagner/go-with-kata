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
    computer move comments live in the chat (later dropped: moves aren't
    listed in the chat).
12. New-game form (players, 9×9 or 13×13, handicap, komi); KataGo plays
    either color or both, switchable on the player cards; resign.
13. Human-like KataGo players (1d, 10k) from KataGo's human SL model.
14. Renamed "Go with Kata" (`ApplicationHelper::APP_NAME`), with the Claude
    features to go behind a preference if the app is hosted.
15. Player chat: the player's own messages, answered by Claude with the
    position and the chat so far, rebuilt from the database for each reply;
    replies stream in, at low effort.
16. Export: the game as SGF, with evaluations and the chat as comments.
17. Playback (|< < > >| and the arrow keys): view any earlier position,
    during or after the game, without changing it. No undo (decided).
18. 19×19: offered in the New game form; 400-visit analysis on that size;
    tap to pick, tap again to play on touch screens; Claude's prompt lists
    the last 30 moves.
19. V1 cleanup: Claude's move removed (its moves were KataGo's); Ask Claude
    streams through the chat's path at low effort; the CLI runs outside the
    repo, which dropped ~15k tokens of project notes from every prompt;
    Docker and system-test scaffolding removed; MIT license; a two-job
    GitHub Actions workflow (checks, tests).

## Next

1. **Chat follow-ups**: measure how much history to send (capped at 20
   messages for now); allow chatting about a finished game; re-measure
   chat and Ask Claude latency now that prompts are ~15k tokens smaller.

## Later (unordered)

- **More from KataGo for Claude's prompts** (ownership is done; these are
  the other gaps, best first):
  - Scores for earlier moves, so "where did I go wrong?" gets facts instead
    of an invented story (measured: asked for Black's biggest mistake in
    game 28, Fable confidently named a move KataGo rated best; no Black
    move lost more than 0.4 points). The clean way is probably to analyze
    every position as it arises, in a job after each move, and store the
    result on the move (`moves.evaluation`, as KataGo's own moves already
    do). That gives every move a score (human-vs-human too), has the
    analysis ready before Ask KataGo or Ask Claude is clicked, and feeds a
    score graph under the board. KataGo's own turn already analyzes the
    position after the human's move, so that search can be recorded rather
    than repeated. Cost: one search per move (~0.3-1s, in the background).
  - Numbers for moves the player mentions ("why not H6?"): the saved search
    holds ~15 candidates, of which the prompt gets 5; others need a search
    confined to that move (`allowMoves`).
  - The opponent's best move (the same search with the other side to
    move), for "what is White threatening?" questions.
  - The human SL model's prediction for the player's rank ("most 10k
    players would push here"), and longer continuations for reading.

- **Hosting it** (to play from a phone or a friend's device). A bundle of
  questions to settle first:
  - Claude: the CLI runs on the owner's subscription, so it can't serve
    other people; hide the Claude features behind a preference (off by
    default), or switch to an API key with its own budget.
  - KataGo needs a GPU to be fast (here, Metal); a CPU-only host would need
    far fewer visits or the human-like players only. Hosting cost follows.
  - Accounts or at least per-player games: today every game is visible to
    anyone who can reach the server.
  - A phone layout pass (the narrow layout works but hasn't been designed
    for touch).
  - Deployment: one machine with SQLite and the long-lived KataGo process
    fits Rails 8's defaults (Kamal; the generated Dockerfile was removed,
    regenerate it then); Solid Queue/Cable instead of the async adapters.

- If moves ever become removable (undo was decided against): saved
  analysis, "Ask KataGo" entries (and their unique index), and clickable
  moves are keyed on the move count, so they'd refer to the wrong position.
- (Should do) Start KataGo in the background when the Rails server boots,
  so the first KataGo move doesn't pay the ~0.9s startup (it then runs
  whenever the server does)
- Hints and an evaluation bar for the human player (KataGo)
- Stronger networks (kata1 b28c512 / b40c768) for 13×13 and 19×19, where
  their extra strength shows; they're ~2–4× slower than b18
- SGF import (export is done); including past games in Claude's context
- Switching Claude to an API key (`anthropic` gem) if the app is ever deployed
- Nicer board (SVG, or a JS board like WGo.js/Shudan via Stimulus)
