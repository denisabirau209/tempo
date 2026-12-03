import Foundation
import SwiftData
import Testing
@testable import Tempo

@MainActor
struct TrackerTests {
    let clock = FakeClock(time(10))
    let container: ModelContainer
    let tracker: Tracker
    let stats = StatsCalculator(calendar: testCalendar)

    init() throws {
        container = try SessionDatabase.makeContainer(inMemory: true)
        tracker = Tracker(clock: clock, context: ModelContext(container))
    }

    private func totals() -> [AppTotal] {
        totals(of: tracker)
    }

    private func totals(of tracker: Tracker) -> [AppTotal] {
        let dayStart = testCalendar.startOfDay(for: clock.now)
        return stats.totalsToday(sessions: tracker.sessions(since: dayStart), now: clock.now)
    }

    private func allSessions() -> [Session] {
        tracker.sessions(since: .distantPast)
    }

    /// "Restarts" Tempo: a new Tracker on top of the same database.
    private func restartedTracker() -> Tracker {
        Tracker(clock: clock, context: ModelContext(container))
    }

    @Test func clionThenFigma() {
        tracker.appActivated(Apps.clion)
        clock.now = time(11)
        tracker.appActivated(Apps.figma)
        clock.now = time(11, 30)
        tracker.stop()

        #expect(totals() == [
            AppTotal(bundleID: Apps.clion.bundleID, appName: "CLion", duration: .seconds(3600)),
            AppTotal(bundleID: Apps.figma.bundleID, appName: "Figma", duration: .seconds(1800)),
        ])
    }

    @Test func sameAppTwiceIsOneSession() {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 20)
        tracker.appActivated(Apps.clion)

        #expect(allSessions().count == 1)
        #expect(tracker.current?.start == time(10))
    }

    @Test func sleepTimeIsNotCounted() {
        tracker.appActivated(Apps.clion)
        clock.now = time(12)
        tracker.willSleep()
        #expect(tracker.current == nil)
        clock.now = time(13)
        tracker.didWake(activeApp: Apps.clion)
        clock.now = time(13, 30)

        // 10:00–12:00 and 13:00–13:30, without the hour of sleep.
        #expect(allSessions().count == 2)
        #expect(totals().map(\.duration) == [.seconds(2 * 3600 + 1800)])
    }

    @Test func activationDuringSleepIsIgnored() {
        tracker.appActivated(Apps.clion)
        clock.now = time(12)
        tracker.willSleep()
        clock.now = time(12, 10)
        tracker.appActivated(Apps.figma)
        clock.now = time(13)
        tracker.didWake(activeApp: Apps.clion)

        #expect(totals().map(\.appName) == ["CLion"])
        #expect(totals().map(\.duration) == [.seconds(2 * 3600)])
    }

    @Test func wakeWithoutActiveAppStartsNothing() {
        tracker.willSleep()
        tracker.didWake(activeApp: nil)
        #expect(tracker.current == nil)

        // Tracking still works afterwards.
        tracker.appActivated(Apps.figma)
        #expect(tracker.current?.appName == "Figma")
    }

    @Test func currentSessionIsIncluded() {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 45)

        #expect(tracker.current != nil)
        #expect(totals().map(\.duration) == [.seconds(45 * 60)])
    }

    @Test func sessionsSurviveRestart() {
        tracker.appActivated(Apps.clion)
        clock.now = time(11)
        tracker.stop()

        clock.now = time(15)
        #expect(totals(of: restartedTracker()).map(\.duration) == [.seconds(3600)])
    }

    @Test func forcedQuitClosesSessionAtLastHeartbeat() {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 30)
        tracker.heartbeat()
        // No stop(), as in a force quit. Relaunch four and a half hours later.
        clock.now = time(15)

        #expect(totals(of: restartedTracker()).map(\.duration) == [.seconds(30 * 60)])
    }

    @Test func fetchKeepsSessionsThatCrossMidnight() {
        clock.now = time(10)
        tracker.appActivated(Apps.figma)
        clock.now = time(11)
        tracker.stop()
        clock.now = time(23)
        tracker.appActivated(Apps.clion)
        clock.now = time(0, 40, day: 2)

        // In progress across midnight, then finished: 40 minutes today either way.
        #expect(totals().map(\.appName) == ["CLion"])
        #expect(totals().map(\.duration) == [.seconds(40 * 60)])
        tracker.stop()
        #expect(totals().map(\.duration) == [.seconds(40 * 60)])
        #expect(tracker.sessions(since: time(0, day: 2)).count == 1)
    }
}
