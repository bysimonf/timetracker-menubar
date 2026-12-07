# Timetracker

A minimal macOS menu bar app for daily work-time tracking and Pomodoro focus sessions.
Local-only: no account, no server, no dependencies.

I built it to replace Toggl, which had become too bloated and unreliable for what I actually use:
seeing at a glance how long I worked today and how many Pomodoros I finished.

```
●●●○ ○○○○ 3:42h      idle or tracking: dots = Pomodoros today, then today's work time
●●●○ ○○○○ 18:32      focus running: countdown
●●●● ○○○○ ☕ 14:05   break running: countdown with a cup
```

<!-- Screenshot: add docs/screenshot.png and uncomment
![Timetracker in the menu bar](docs/screenshot.png)
-->

## Features

- **Tracking**: an open-ended stopwatch.
- **Pomodoro**: 25 min focus, then a 5 min break automatically (a 15 min break after every 4th completed focus).
  When a break ends you get a notification and the app goes back to idle.
- Switching between tracking and a Pomodoro takes one click and never loses time.
- A Pomodoro stopped early still counts as work time but earns no dot.
- Popover: today's total, start/stop buttons, and a Monday–Sunday week view with hours per day and the week
  total. You can page back through previous weeks.
- Sleep ends the running session. If the app is killed, the session is closed at the last heartbeat
  (written every minute), so the gap isn't counted.

## Build and run

Requirements: macOS 14 or later and the Xcode Command Line Tools (full Xcode is not needed).

```bash
xcode-select --install
```

```bash
make app        # builds build/Timetracker.app
make run        # builds and opens it
make install    # copies it to /Applications
```

Without `make`: `swift build` for a debug build, `./scripts/bundle.sh` for the `.app`.
`swift run` also works, but notifications only show up when the app runs from the bundle.

The app is ad-hoc signed, not notarized. A copy downloaded on another Mac needs right-click → Open the first time.

### Tests

```bash
make test
```

The tests cover the acceptance checklist: live totals, lossless switching, dots, the long-break cycle,
the midnight reset, week totals (including DST), persistence, crash recovery and sleep.

## Data

Sessions are stored in `~/Library/Application Support/Timetracker/sessions.json`, written atomically on every
state change:

```json
{ "id": "…", "type": "pomodoro", "start": "2026-12-07T09:00:00Z", "end": "2026-12-07T09:25:00Z", "completed": true }
```

`type` is `tracking`, `pomodoro`, `shortBreak` or `longBreak`. `end` is `null` while a session is running.
Sessions that cross midnight are split across days in the totals, and weeks start on Monday (ISO 8601).

### Development switches

| Variable | Effect |
|---|---|
| `TIMETRACKER_DATA_DIR=/some/dir` | Use another data folder (keeps your real data out of experiments) |
| `TIMETRACKER_TIME_SCALE=60` | Run all timers 60× faster (25 min focus becomes 25 s) |

```bash
open -n --env TIMETRACKER_DATA_DIR=/tmp/tt --env TIMETRACKER_TIME_SCALE=60 build/Timetracker.app
```

## Project layout

```
Sources/TimetrackerCore/   model, JSON store, timer state machine, day/week stats, label formatting
Sources/Timetracker/       SwiftUI MenuBarExtra app, popover, notifications, sleep/quit handling
Tests/                     Swift Testing suite for the core
scripts/bundle.sh          wraps the release binary into a .app (LSUIElement, no Dock icon)
```

## License

MIT, see [LICENSE](LICENSE).
