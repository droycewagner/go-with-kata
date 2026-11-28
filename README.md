# go-with-kata

Go with Kata: play Go in the browser with KataGo as a strong opponent and
Claude (through the Claude Code CLI) to talk the position through. A personal
Rails 8 app that runs locally.

KataGo can play either color or both, at full strength or like a human 1d or
10k player. "KataGo's move" plays KataGo's choice for whichever color is up,
with its evaluation. "Ask KataGo" lists its top candidate moves in the game's
chat; click one to play it. "Ask Claude" posts Claude's read on the position,
using KataGo's analysis as context, and you can chat with Claude about the
game; Claude doesn't play. When both players pass, KataGo's ownership estimate
is used to count the game under Japanese rules, and the final board shows
territory and dead stones. Games export as SGF.

## Requirements

- Ruby (version in `.ruby-version`)
- For Claude: the [Claude Code](https://claude.com/claude-code) CLI, signed
  in (`claude` on your `PATH`)
- For KataGo: `brew install katago` (the Homebrew package includes neural
  network models)
- Optional, for human-like KataGo players ("KataGo 10k", "KataGo 1d"):
  KataGo's human SL model, from the
  [v1.15.0 release](https://github.com/lightvector/KataGo/releases/tag/v1.15.0):

      mkdir -p storage/katago
      curl -L -o storage/katago/b18c384nbt-humanv0.bin.gz \
        https://github.com/lightvector/KataGo/releases/download/v1.15.0/b18c384nbt-humanv0.bin.gz

  Without it, only full-strength KataGo is offered.

Neither is needed to run the tests.

## Setup

    bin/setup     # install gems, prepare the database
    bin/dev       # http://localhost:3000
    bin/phone     # http://kata-go.local for phones on the same Wi-Fi (macOS)
    bin/rails test
    bin/ci        # tests, RuboCop, Brakeman, and the audits

## Configuration

Defaults live in `config/initializers/claude.rb` and
`config/initializers/katago.rb` (restart the server after changing them).
Environment variables override the main ones:

| Variable | Default | |
|---|---|---|
| `CLAUDE_MODEL` | `opus` | Model alias or ID passed to `claude --model` |
| `CLAUDE_CHAT_EFFORT` | `low` | Effort for `claude --effort`, for chat and Ask Claude (blank for the CLI default) |
| `CLAUDE_COMMAND` | `claude` | Path to the Claude Code CLI |
| `KATAGO_MODEL` | newest `/opt/homebrew/share/katago/kata1-*.bin.gz` | KataGo network file |
| `KATAGO_COMMAND` | `katago` | Path to KataGo |
| `KATAGO_HUMAN_MODEL` | `storage/katago/b18c384nbt-humanv0.bin.gz`, if present | Human SL model for human-like players |

Limits on Claude: 90s per call, `--max-budget-usd 0.50` per call, 300 calls
per hour (counted in the `claude_calls` table). The CLI runs from a directory
outside the project, without your own Claude Code settings.

KataGo runs as one long-lived process (started on first use), searching 100
visits per move, 400 for the analysis on 19×19 and when counting the score,
with a 30s timeout; engine settings are in `config/katago/analysis.cfg` and
logs go to `log/katago/`.

## Checking the rules and scoring

Two local commands compare our Go code with reference implementations on
random games (not run in CI):

    bin/rails crosscheck:rules                               # needs GNU Go: brew install gnu-go
    GOSCORER=path/to/goscorer.py bin/rails crosscheck:scoring

`goscorer.py` is from https://github.com/lightvector/goscorer (`python/`).

See `docs/plan.md` for the roadmap and `CLAUDE.md` for conventions and design
decisions.

## License

MIT (see `LICENSE`). Included third-party code, also MIT: Pico CSS
(`vendor/stylesheets/pico.min.css`) and a Ruby port of lightvector's goscorer
(`app/models/go/territory_scoring.rb`), each with its notice in the file. Rule
test cases in `test/models/go/board_sabaki_test.rb` come from Sabaki's
go-board (MIT).
