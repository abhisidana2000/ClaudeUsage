# ClaudeUsage

A minimal macOS menu bar app that shows how much of your Claude 5-hour session limit is left and when it resets, e.g. `81% · 3h21m`.

It reads the Claude Code OAuth token from the login keychain (`Claude Code-credentials`) and checks `api.anthropic.com/api/oauth/usage` every 5 minutes (more often gets rate-limited). It shows `–` if the token is missing or expired (run `claude` to refresh it).

The menu also shows what your Claude Code usage today and this month so far (e.g. `Dec 1–15`) would cost at API list prices. On a Pro or Max subscription this is not what you are billed. It updates every hour, or on Refresh. It is computed from the logs in `~/.claude/projects`, so it covers only Claude Code on this Mac, and only logs that Claude Code has not yet cleaned up (30 days by default). Prices are hardcoded in `Costs.swift`; a `+` after an amount means a model is missing there. `ClaudeUsage --check` runs a self-check and prints the totals.

## Build & install

```sh
./build.sh
```

Requires the Xcode command line tools (`swiftc`). Installs to `/Applications`.
