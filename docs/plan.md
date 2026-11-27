# Roadmap

Current status and the reasons behind past decisions are in `CLAUDE.md`.

## Done

1. Rails 8 app, Go rules engine (captures, suicide, simple ko), playable
   two-player board.
2. "Claude's move": Claude plays the next move via the Claude Code CLI, with
   retries for illegal moves, a per-game turn lock, and an hourly call limit.
3. "KataGo's move": KataGo plays its top choice via `katago analysis`; both
   computer players share one job, controller, and turn lock.

## Next

1. **Scoring.** When both players pass, ask KataGo for ownership
   (`includeOwnership`) to find dead stones and territory, and record a real
   result ("White wins by 3.5"). Show dead stones and territory on the final
   board.
2. **Claude with KataGo's analysis.** Add KataGo's top candidates (win rate,
   score lead, principal variation) to Claude's prompt so it plays and
   explains stronger moves. Open question: does Claude choose among KataGo's
   candidates, or play its own move with KataGo as a reference?
3. **Chat panel.** `Message` (game, role, body); a form in the side panel;
   a job that answers through `Claude::Cli` (same call log and limit) with the
   current position and move list in the prompt. Computer move comments
   appear in the chat.
4. **Automatic opponent.** A per-game setting for which color Claude or
   KataGo plays; after a human move, request the computer's move
   automatically. No computer-vs-computer autoplay.

## Later (unordered)

- Hints and an evaluation bar for the human player (KataGo)
- A human-like KataGo network for a weaker, rank-matched opponent
- SGF export/import; including past games in Claude's context
- Undo, resign, handicap and komi options; 13×13 and 19×19 in the UI
- Streaming chat replies (`claude -p --output-format stream-json`)
- A long-lived KataGo process if per-request startup becomes noticeable
- Switching Claude to an API key (`anthropic` gem) if the app is ever deployed
- Nicer board (SVG, or a JS board like WGo.js/Shudan via Stimulus)
