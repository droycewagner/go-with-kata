# go-server

Play Go against Claude in the browser. A personal Rails 8 app; see
`docs/plan.md` for the roadmap and `CLAUDE.md` for conventions.

## Setup

Requires Ruby (see `.ruby-version`) and, for playing against Claude, the
Claude Code CLI signed in to your account.

    bin/setup     # install gems, prepare the database
    bin/dev       # http://localhost:3000
    bin/rails test
