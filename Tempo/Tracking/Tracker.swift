import Foundation
import Observation
import SwiftData

/// Turns events (activation, pause, resume, idle) into persisted sessions.
@Observable
final class Tracker {
    /// What `checkIdle` noticed.
    enum IdleChange: Equatable {
        /// No input for `idleThreshold`; the session was closed at `lastInput`.
        case wentIdle(lastInput: Date)
        /// Input again after an idle pause.
        case cameBack
    }

    private(set) var current: Session?
    private var pauses: Set<PauseReason> = []
    /// How long without keyboard or mouse input counts as being away.
    @ObservationIgnored var idleThreshold: TimeInterval

    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let idleSource: IdleTimeSource
    @ObservationIgnored private let ignoredBundleIDs: Set<String>
    /// The most recently activated work app, even if it was activated during a pause.
    @ObservationIgnored private var lastActivated: ActiveApp?

    init(clock: AppClock, context: ModelContext,
         idleSource: IdleTimeSource = SystemIdleTimeSource(),
         idleThreshold: TimeInterval = 5 * 60,
         ignoredBundleIDs: Set<String> = IgnoredApps.bundleIDs) {
        self.clock = clock
        self.context = context
        self.idleSource = idleSource
        self.idleThreshold = idleThreshold
        self.ignoredBundleIDs = ignoredBundleIDs
        closeUnfinishedSessions()
    }

    var isPaused: Bool { !pauses.isEmpty }

    var isIdle: Bool { pauses.contains(.idle) }

    func isIgnored(_ app: ActiveApp) -> Bool {
        ignoredBundleIDs.contains(app.bundleID)
    }

    func appActivated(_ app: ActiveApp) {
        if !isIgnored(app) {
            lastActivated = app
        }
        // Ignore activations during a pause, otherwise the pause would count.
        guard !isPaused else { return }
        // A system process: the previous app's session ends, and no new one starts.
        guard !isIgnored(app) else {
            closeCurrent()
            save()
            return
        }
        // Same app: the current session continues.
        guard current?.bundleID != app.bundleID else { return }

        closeCurrent()
        let session = Session(appName: app.name, bundleID: app.bundleID, start: clock.now)
        context.insert(session)
        current = session
        save()
    }

    /// `moment` is when the pause really started, if that was before now.
    func pause(_ reason: PauseReason, at moment: Date? = nil) {
        pauses.insert(reason)
        closeCurrent(at: moment)
        save()
    }

    /// Called periodically: pauses after `idleThreshold` without input, and
    /// resumes with `activeApp` (the frontmost app) once there is input again.
    @discardableResult
    func checkIdle(activeApp: ActiveApp?) -> IdleChange? {
        let idleSeconds = idleSource.secondsSinceLastInput
        if idleSeconds >= idleThreshold {
            guard !isIdle else { return nil }
            // Close at the last input, not now: the wait until it was noticed
            // was already time away from the Mac.
            let lastInput = clock.now.addingTimeInterval(-idleSeconds)
            pause(.idle, at: lastInput)
            return .wentIdle(lastInput: lastInput)
        }
        guard isIdle else { return nil }
        resume(.idle, activeApp: activeApp)
        return .cameBack
    }

    /// `activeApp` is the frontmost app at resume time, if known.
    func resume(_ reason: PauseReason, activeApp: ActiveApp?) {
        pauses.remove(reason)
        if reason.endsScreenPauses {
            pauses.subtract(PauseReason.screenPauses)
            // Unlocking takes typing a password: the user is no longer idle either.
            pauses.remove(.idle)
        }
        guard !isPaused else { return }

        // Right after unlocking, the frontmost app can still be the lock screen;
        // then the last work app activated is the better guess.
        let candidates = [activeApp, lastActivated].compactMap { $0 }
        if let app = candidates.first(where: { !isIgnored($0) }) {
            appActivated(app)
        }
    }

    /// Closes the session in progress (for example, when Tempo quits).
    func stop() {
        closeCurrent()
        save()
    }

    /// Called periodically: records that the current session is still in progress.
    func heartbeat() {
        guard let current else { return }
        current.lastSeen = clock.now
        save()
    }

    /// Sessions that overlap the period after `date`, plus the one in progress.
    func sessions(since date: Date) -> [Session] {
        let descriptor = FetchDescriptor<Session>(
            predicate: #Predicate { $0.end == nil || $0.lastSeen >= date },
            sortBy: [SortDescriptor(\.start)])
        return fetch(descriptor)
    }

    /// Closes the session at `moment` (now if nil), but never before it started.
    private func closeCurrent(at moment: Date? = nil) {
        if let current {
            current.close(at: max(moment ?? clock.now, current.start))
        }
        current = nil
    }

    /// Closes sessions left open by a run that was force quit.
    private func closeUnfinishedSessions() {
        let unfinished = fetch(FetchDescriptor<Session>(predicate: #Predicate { $0.end == nil }))
        guard !unfinished.isEmpty else { return }
        for session in unfinished {
            session.close(at: session.lastSeen)
        }
        save()
    }

    private func fetch(_ descriptor: FetchDescriptor<Session>) -> [Session] {
        do {
            return try context.fetch(descriptor)
        } catch {
            print("[Tempo] Failed to read sessions: \(error)")
            return []
        }
    }

    private func save() {
        do {
            try context.save()
        } catch {
            print("[Tempo] Failed to save: \(error)")
        }
    }
}
