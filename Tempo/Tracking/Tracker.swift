import Foundation
import Observation
import SwiftData

/// Turns events (activation, pause, resume) into persisted sessions.
@Observable
final class Tracker {
    private(set) var current: Session?

    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let ignoredBundleIDs: Set<String>
    @ObservationIgnored private var pauses: Set<PauseReason> = []
    /// The most recently activated work app, even if it was activated during a pause.
    @ObservationIgnored private var lastActivated: ActiveApp?

    init(clock: AppClock, context: ModelContext,
         ignoredBundleIDs: Set<String> = IgnoredApps.bundleIDs) {
        self.clock = clock
        self.context = context
        self.ignoredBundleIDs = ignoredBundleIDs
        closeUnfinishedSessions()
    }

    var isPaused: Bool { !pauses.isEmpty }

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

    func pause(_ reason: PauseReason) {
        pauses.insert(reason)
        closeCurrent()
        save()
    }

    /// `activeApp` is the frontmost app at resume time, if known.
    func resume(_ reason: PauseReason, activeApp: ActiveApp?) {
        pauses.remove(reason)
        if reason.endsScreenPauses {
            pauses.subtract(PauseReason.screenPauses)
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

    private func closeCurrent() {
        current?.close(at: clock.now)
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
