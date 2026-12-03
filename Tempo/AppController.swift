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
            fatalError("Nu pot deschide baza de date: \(error)")
        }
        self.lastRefresh = clock.now
    }

    /// True when the app is launched only as a host for unit tests.
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func start() {
        watcher.onActivate = { [weak self] app in
            self?.log("→ \(app.name) (\(app.bundleID))")
            self?.tracker.appActivated(app)
            self?.refresh()
        }
        watcher.onSleep = { [weak self] in
            self?.log("sleep")
            self?.tracker.willSleep()
            self?.refresh()
        }
        watcher.onWake = { [weak self] app in
            self?.log("wake → \(app?.name ?? "nicio aplicație activă")")
            self?.tracker.didWake(activeApp: app)
            self?.refresh()
        }
        watcher.start()

        let saved = tracker.sessions(since: Calendar.current.startOfDay(for: clock.now))
        log("sesiuni de azi deja salvate: \(saved.count)")

        // Notifications only arrive on changes, so we ask for the first app ourselves.
        if let app = watcher.frontmostApp {
            log("pornire → \(app.name) (\(app.bundleID))")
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
        log("oprire")
    }

    func todayTotals() -> [AppTotal] {
        let stats = StatsCalculator()
        let sessions = tracker.sessions(since: stats.calendar.startOfDay(for: lastRefresh))
        return stats.totalsToday(sessions: sessions, now: lastRefresh)
    }

    private func refresh() {
        lastRefresh = clock.now
    }

    private func log(_ message: String) {
        print("[Tempo \(clock.now.formatted(date: .omitted, time: .standard))] \(message)")
    }
}
