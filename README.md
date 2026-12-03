# Tempo

A native macOS app that automatically records how long you spend in each app and shows where your time goes, by category.

> 🚧 **Work in progress.** The project is at an early stage: the tracking logic is in development and the final interface is being designed in Figma.

## What it does

Planned features:

- Automatically records the time spent in each app
- Groups time into categories, such as University, Design and Personal
- Shows your day in the MacBook notch, in a Dynamic Island style, with a menu bar icon for Macs without a notch
- Summarizes your week in a report with charts

## Screenshots

*Screenshots coming soon.*

## Status / Roadmap

- [ ] App activity tracking (core logic)
- [ ] Daily totals per app
- [ ] Local persistence (SwiftData)
- [ ] Notch interface
- [ ] Menu bar fallback
- [ ] Categories and idle detection
- [ ] Weekly report with charts

## Tech stack

Swift, SwiftUI, AppKit, SwiftData, Swift Charts, Swift Testing

## Requirements

- macOS 14 or later
- Xcode

## Getting started

1. Clone the repository:
   ```bash
   git clone https://github.com/denisabirau209/tempo.git
   ```
2. Open `Tempo.xcodeproj` in Xcode.
3. Press ⌘R to build and run.

## Privacy

All data stays on your Mac. Tempo has no servers and sends no analytics or tracking data anywhere.

## License

Released under the [MIT License](LICENSE).
