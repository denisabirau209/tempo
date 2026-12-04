import AppKit
import Observation
import SwiftData

/// Wires the pieces together: AppWatcher → Tracker, plus a refresh timer.
@Observable
final class AppController {
    enum Role: Equatable {
        /// The one copy that tracks apps and saves to the real database.
        case tracking
        /// Launched by Xcode for unit tests or Previews: an in-memory database, no tracking.
        case developerTool
        /// Another copy of Tempo is already tracking: this one must quit.
        case duplicate
    }

    let tracker: Tracker
    let role: Role
    /// Changes periodically so the menu recomputes the totals.
    private(set) var lastRefresh: Date

    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let watcher = AppWatcher()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let lock: SingleInstanceLock?

    init(clock: AppClock = SystemClock()) {
        self.clock = clock
        (role, lock) = Self.claimRole()
        do {
            // Only the tracking copy opens the real database. The lock is taken
            // first, because opening the database also closes sessions left open
            // by an earlier run, and those must not belong to a copy still running.
            let container = try SessionDatabase.makeContainer(inMemory: role != .tracking)
            self.tracker = Tracker(clock: clock, context: ModelContext(container))
        } catch {
            // Without a database, Tempo would seem to work but lose everything.
            fatalError("Cannot open the database: \(error)")
        }
        self.lastRefresh = clock.now
    }

    private static func claimRole() -> (Role, SingleInstanceLock?) {
        guard LaunchMode.current == .app else { return (.developerTool, nil) }
        do {
            return (.tracking, try SingleInstanceLock(url: SingleInstanceLock.defaultURL))
        } catch SingleInstanceLock.LockError.alreadyLocked {
            return (.duplicate, nil)
        } catch {
            // The lock only guards against a rare mistake; don't stop tracking over it.
            print("[Tempo] Could not create the single-instance lock: \(error)")
            return (.tracking, nil)
        }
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
