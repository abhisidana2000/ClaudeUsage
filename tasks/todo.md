# Show today / month-to-date cost in the menu

- [x] `Costs.swift`: price Claude Code logs per day → verify: `--check` asserts pass, totals match an independent Python count
- [x] Menu rows "Today" and "Dec 1–31" → verify: menu of the installed app
- [x] README and build.sh updated → verify: `./build.sh` installs and launches

## Review

- App totals equal an independent Python count of the same logs. Menu titles were read from a running scratch build.
- Installed with `./build.sh`. Costs refresh hourly, the limit percentage every 5 minutes. The cost view was checked from rendered light and dark images.
