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
12. New-game form (players, 9×9 or 13×13, handicap, komi); KataGo plays
    either color or both, switchable on the player cards; resign.
13. Human-like KataGo players (1d, 10k) from KataGo's human SL model.
14. Renamed "Go with Kata" (`ApplicationHelper::APP_NAME`), with the Claude
    features to go behind a preference if the app is hosted.
15. Player chat: the player's own messages, answered by Claude with the
    position and the chat so far, rebuilt from the database for each reply.

## Next

1. **Move navigation / undo** (see Later for the known issues it exposes).
2. **Chat follow-ups**: measure how much history to send (capped at 20
   messages for now); allow chatting about a finished game; consider
   streaming replies (~12–15s each today) or a long-lived `claude` process
   (`--input-format stream-json`, ~1s replies) if the wait bothers.

## Later (unordered)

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
    fits Rails 8's defaults (Kamal); Solid Queue/Cable instead of the async
    adapters.

- Known issues to address with the features that expose them (from a code
  review):
  - Before undo: saved analysis, "Ask KataGo" entries (and their unique
    index), and clickable moves are keyed on the move count. After an undo
    and a different move they'd refer to the wrong position. Key them on the
    position (e.g. the last move's id) or clear them on undo.
- (Should do) Start KataGo in the background when the Rails server boots,
  so the first KataGo move doesn't pay the ~0.9s startup (it then runs
  whenever the server does)
- Move navigation buttons (|< < > >|): during play they take moves back
  (undo, as a learning aid); after the game they only replay. Needs some
  rework: today the game is just its move list, and an undo would mean
  deleting moves (and their comments, scores, and turn state) cleanly
- Hints and an evaluation bar for the human player (KataGo)
- Stronger networks (kata1 b28c512 / b40c768) for 13×13 and 19×19, where
  their extra strength shows; they're ~2–4× slower than b18
- SGF export/import; including past games in Claude's context
- Undo; 19×19 in the UI (the board needs layout work at that size)
- Streaming chat replies (`claude -p --output-format stream-json`)
- Switching Claude to an API key (`anthropic` gem) if the app is ever deployed
- Nicer board (SVG, or a JS board like WGo.js/Shudan via Stimulus)
