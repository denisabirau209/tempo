import Foundation
import Observation
import SwiftData

/// Turns events (activation, sleep, wake) into persisted sessions.
@Observable
final class Tracker {
    private(set) var current: Session?

    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var isAsleep = false

    init(clock: AppClock, context: ModelContext) {
        self.clock = clock
        self.context = context
        closeUnfinishedSessions()
    }

    func appActivated(_ app: ActiveApp) {
        // Ignore activations between sleep and wake, otherwise sleep time would count.
        guard !isAsleep else { return }
        // Same app: the current session continues.
        guard current?.bundleID != app.bundleID else { return }

        closeCurrent()
        let session = Session(appName: app.name, bundleID: app.bundleID, start: clock.now)
        context.insert(session)
        current = session
        save()
    }

    func willSleep() {
        isAsleep = true
        closeCurrent()
        save()
    }

    func didWake(activeApp: ActiveApp?) {
        isAsleep = false
        if let activeApp {
            appActivated(activeApp)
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
            print("[Tempo] Eroare la citirea sesiunilor: \(error)")
            return []
        }
    }

    private func save() {
        do {
            try context.save()
        } catch {
            print("[Tempo] Eroare la salvare: \(error)")
        }
    }
}
