# ClaudeUsage

A minimal macOS menu bar app that shows how much of your Claude 5-hour session limit is left and when it resets, e.g. `81% · 3h21m`.

It reads the Claude Code OAuth token from the login keychain (`Claude Code-credentials`) and checks `api.anthropic.com/api/oauth/usage` every 5 minutes (more often gets rate-limited). It shows `–` if the token is missing or expired (run `claude` to refresh it).

## Build & install

```sh
./build.sh
```

Requires the Xcode command line tools (`swiftc`). Installs to `/Applications`.
