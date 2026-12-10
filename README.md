# Tempo

[![CI](https://github.com/denisabirau209/tempo/actions/workflows/ci.yml/badge.svg)](https://github.com/denisabirau209/tempo/actions/workflows/ci.yml)

A native macOS app that automatically records how long you spend in each app and shows where your time goes, by category.

> 🚧 **Work in progress.** Tracking, categories and weekly totals work and are covered by tests. The final interface (notch and menu bar) is being designed in Figma; the current panel is temporary.

## What it does

- Records the time spent in each app, in the background, from the menu bar (no Dock icon)
- Pauses while the Mac sleeps, the screen is locked or off, or the screensaver runs
- Pauses after 5 minutes without keyboard or mouse input, counting only up to the last input
- Skips system processes such as the login window and Notification Centre
- Groups apps into categories (University, Design, Coding, Socials, Personal) using rules by app; apps without a rule are Uncategorized
- Shows today's total by category in a menu bar panel; click a category to see its apps
- Shows this week's total compared with last week
- Keeps the time if Tempo is force quit: progress is saved every 15 seconds

Planned: the day in the MacBook notch in a Dynamic Island style, a weekly report with charts, settings to edit categories and the idle time, and launch at login.

## Screenshots

*Screenshots coming soon.*

## Status / Roadmap

- [x] App activity tracking (core logic)
- [x] Daily totals per app
- [x] Local persistence (SwiftData)
- [x] Pauses for sleep, screen lock and idle time
- [x] Categories
- [x] Weekly totals
- [x] Temporary menu bar panel
- [ ] Notch interface
- [ ] Menu bar design
- [ ] Weekly report with charts
- [ ] Settings
- [ ] Launch at login

## Tech stack

Swift, SwiftUI, AppKit, SwiftData, Swift Testing, GitHub Actions

## Requirements

- macOS 14 or later
- Xcode 26 or later

## Getting started

1. Clone the repository:
   ```bash
   git clone https://github.com/denisabirau209/tempo.git
   ```
2. Open `Tempo.xcodeproj` in Xcode.
3. Press ⌘R to build and run. Tempo appears as an hourglass in the menu bar.
4. Run the unit tests (the same command runs on GitHub for every push and pull request to `main`):
   ```bash
   xcodebuild test -project Tempo.xcodeproj -scheme Tempo -destination 'platform=macOS' \
     -skip-testing:TempoUITests CODE_SIGNING_ALLOWED=NO
   ```

## Privacy

All data stays on your Mac, in Tempo's own sandboxed folder. Tempo records only which apps you used (name and identifier) and when: no window titles, no keystrokes, no screenshots. Idle detection reads only how many seconds have passed since the last input. The app has no network access and sends nothing anywhere.

## License

Released under the [MIT License](LICENSE).
