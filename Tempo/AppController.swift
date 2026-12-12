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

    /// Idle time before tracking pauses, unless the user default
    /// `idleThresholdSeconds` says otherwise (Settings will write it later).
    static let defaultIdleThreshold: TimeInterval = 5 * 60

    let tracker: Tracker
    let rules: CategoryRules
    let launchAtLogin: LaunchAtLogin
    let role: Role
    /// Changes periodically so the menu recomputes the totals.
    private(set) var lastRefresh: Date
    /// Categories opened in the panel. Kept here rather than in the view, so
    /// they stay open between openings of the panel while Tempo runs.
    private(set) var expandedCategories: Set<AppCategory> = []

    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let watcher = AppWatcher()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var idleTimer: Timer?
    @ObservationIgnored private let lock: SingleInstanceLock?

    init(clock: AppClock = SystemClock(), loginItems: LoginItemService = SystemLoginItemService()) {
        self.clock = clock
        self.launchAtLogin = LaunchAtLogin(service: loginItems, appPath: Bundle.main.bundlePath)
        (role, lock) = Self.claimRole()
        do {
            // Only the tracking copy opens the real database. The lock is taken
            // first, because opening the database also closes sessions left open
            // by an earlier run, and those must not belong to a copy still running.
            let container = try SessionDatabase.makeContainer(inMemory: role != .tracking)
            let context = ModelContext(container)
            self.tracker = Tracker(
                clock: clock, context: context,
                idleSource: SystemIdleTimeSource(),
                idleThreshold: Self.idleThreshold(from: .standard))
            let rules = CategoryRules(context: context)
            rules.addMissingDefaults()
            self.rules = rules
        } catch {
            // Without a database, Tempo would seem to work but lose everything.
            fatalError("Cannot open the database: \(error)")
        }
        self.lastRefresh = clock.now
    }

    private static func idleThreshold(from defaults: UserDefaults) -> TimeInterval {
        let seconds = defaults.double(forKey: "idleThresholdSeconds")
        return seconds > 0 ? seconds : defaultIdleThreshold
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
            log("resumed: \(reason.logName), \(trackingState)")
            refresh()
        }
        watcher.start()

        let saved = tracker.sessions(since: Calendar.current.startOfDay(for: clock.now))
        log("sessions already saved today: \(saved.count)")
        log("launch at login: \(launchAtLogin.state), running from \(Bundle.main.bundlePath)")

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

        // Checked more often than the heartbeat: coming back is only noticed
        // here, and the seconds until then are not counted.
        let idleTimer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkIdle()
            }
        }
        RunLoop.main.add(idleTimer, forMode: .common)
        self.idleTimer = idleTimer
        log("idle pause after \(Int(tracker.idleThreshold)) s without input")
    }

    private func checkIdle() {
        switch tracker.checkIdle(activeApp: watcher.frontmostApp) {
        case .wentIdle(let lastInput):
            log("paused: idle, last input at \(lastInput.formatted(date: .omitted, time: .standard))")
            refresh()
        case .cameBack:
            log("resumed: idle, \(trackingState)")
            refresh()
        case nil:
            break
        }
    }

    private var trackingState: String {
        tracker.isPaused ? "still paused" : "→ \(tracker.current?.appName ?? "no tracked app")"
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        idleTimer?.invalidate()
        idleTimer = nil
        watcher.stop()
        tracker.stop()
        log("quit")
    }

    func todaySummary() -> DaySummary {
        let stats = StatsCalculator()
        let sessions = trackedSessions(since: stats.calendar.startOfDay(for: lastRefresh))
        return stats.summary(
            of: stats.totalsToday(sessions: sessions, now: lastRefresh),
            rules: rules.all())
    }

    /// This week so far, compared with last week up to the same moment.
    func weekReport() -> WeekReport {
        let weekly = WeeklyStats()
        // From last Monday: the comparison needs last week too.
        let since = Calendar.current.date(
            byAdding: .day, value: -7, to: weekly.weekStart(containing: lastRefresh))!
        return weekly.report(
            sessions: trackedSessions(since: since),
            weekContaining: lastRefresh,
            now: lastRefresh,
            rules: rules.all())
    }

    /// Also hides sessions of ignored processes saved before they were ignored.
    private func trackedSessions(since date: Date) -> [Session] {
        tracker.sessions(since: date).filter { !IgnoredApps.bundleIDs.contains($0.bundleID) }
    }

    /// Opens a closed category in the panel, or closes an open one.
    func toggle(_ category: AppCategory) {
        if expandedCategories.contains(category) {
            expandedCategories.remove(category)
        } else {
            expandedCategories.insert(category)
        }
    }

    /// Recomputes the totals now (for example, when the panel opens).
    func refresh() {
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
        case .idle: "idle"
        }
    }
}
