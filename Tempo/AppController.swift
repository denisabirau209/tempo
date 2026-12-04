import AppKit
import Observation
import SwiftData

/// Wires the pieces together: AppWatcher → Tracker, plus a refresh timer.
@Observable
final class AppController {
    let tracker: Tracker
    /// Changes periodically so the menu recomputes the totals.
    private(set) var lastRefresh: Date

    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let watcher = AppWatcher()
    @ObservationIgnored private var timer: Timer?

    init(clock: AppClock = SystemClock()) {
        self.clock = clock
        do {
            let container = try SessionDatabase.makeContainer(inMemory: Self.isRunningTests)
            self.tracker = Tracker(clock: clock, context: ModelContext(container))
        } catch {
            // Without a database, Tempo would seem to work but lose everything.
            fatalError("Cannot open the database: \(error)")
        }
        self.lastRefresh = clock.now
    }

    /// True when the app is launched only as a host for unit tests.
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func start() {
        watcher.onActivate = { [weak self] app in
            guard let self else { return }
            let note = tracker.isIgnored(app) ? " – ignored" : ""
            log("→ \(app.name) (\(app.bundleID))\(note)")
            tracker.appActivated(app)
            refresh()
        }
        watcher.onPause = { [weak self] reason in
            self?.log("paused: \(reason.logName)")
            self?.tracker.pause(reason)
            self?.refresh()
        }
        watcher.onResume = { [weak self] reason, app in
            guard let self else { return }
            tracker.resume(reason, activeApp: app)
            let state = tracker.isPaused
                ? "still paused"
                : "→ \(tracker.current?.appName ?? "no tracked app")"
            log("resumed: \(reason.logName), \(state)")
            refresh()
        }
        watcher.start()

        let saved = tracker.sessions(since: Calendar.current.startOfDay(for: clock.now))
        log("sessions already saved today: \(saved.count)")

        // Notifications only arrive on changes, so we ask for the first app ourselves.
        if let app = watcher.frontmostApp {
            log("launch → \(app.name) (\(app.bundleID))")
            tracker.appActivated(app)
        }

        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tracker.heartbeat()
                self?.refresh()
            }
        }
        // .common: the timer keeps firing while the menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        watcher.stop()
        tracker.stop()
        log("quit")
    }

    func todaySummary() -> DaySummary {
        let stats = StatsCalculator()
        // Also hides sessions of ignored processes saved before they were ignored.
        let sessions = tracker.sessions(since: stats.calendar.startOfDay(for: lastRefresh))
            .filter { !IgnoredApps.bundleIDs.contains($0.bundleID) }
        return stats.summary(of: stats.totalsToday(sessions: sessions, now: lastRefresh))
    }

    private func refresh() {
        lastRefresh = clock.now
    }

    private func log(_ message: String) {
        print("[Tempo \(clock.now.formatted(date: .omitted, time: .standard))] \(message)")
    }
}

private extension PauseReason {
    var logName: String {
        switch self {
        case .systemSleep: "sleep"
        case .screenLocked: "screen locked"
        case .screensaver: "screensaver"
        case .displaySleep: "display off"
        case .sessionInactive: "another user active"
        }
    }
}
