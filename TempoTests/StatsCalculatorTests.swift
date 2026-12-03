import Foundation
import SwiftData
import Testing
@testable import Tempo

@MainActor
struct StatsCalculatorTests {
    let stats = StatsCalculator(calendar: testCalendar)
    let context: ModelContext

    init() throws {
        context = ModelContext(try SessionDatabase.makeContainer(inMemory: true))
    }

    private func session(_ app: ActiveApp, _ start: Date, _ end: Date?) -> Session {
        let session = Session(appName: app.name, bundleID: app.bundleID, start: start, end: end)
        context.insert(session)
        return session
    }

    @Test func finishedSessionOverMidnightCountsOnlyToday() {
        let sessions = [session(Apps.clion, time(23, day: 1), time(0, 40, day: 2))]
        let totals = stats.totalsToday(sessions: sessions, now: time(9, day: 2))
        #expect(totals.map(\.duration) == [.seconds(40 * 60)])
    }

    @Test func runningSessionOverMidnightCountsOnlyToday() {
        let sessions = [session(Apps.clion, time(22, day: 1), nil)]
        let totals = stats.totalsToday(sessions: sessions, now: time(1, day: 2))
        #expect(totals.map(\.duration) == [.seconds(3600)])
    }

    @Test func yesterdayIsIgnored() {
        let sessions = [session(Apps.clion, time(10, day: 1), time(11, day: 1))]
        #expect(stats.totalsToday(sessions: sessions, now: time(9, day: 2)).isEmpty)
    }

    @Test func sessionsOfSameAppAddUpAndSortDescending() {
        let sessions = [
            session(Apps.figma, time(9), time(9, 30)),
            session(Apps.clion, time(9, 30), time(9, 50)),
            session(Apps.clion, time(10), time(10, 20)),
        ]
        let totals = stats.totalsToday(sessions: sessions, now: time(12))
        #expect(totals.map(\.appName) == ["CLion", "Figma"])
        #expect(totals.map(\.duration) == [.seconds(40 * 60), .seconds(30 * 60)])
    }

    @Test func sessionDuration() {
        #expect(session(Apps.clion, time(10), nil).duration(until: time(10, 5)) == .seconds(300))
        #expect(session(Apps.clion, time(10), time(11)).duration(until: time(15)) == .seconds(3600))
        #expect(session(Apps.clion, time(10), nil).duration(until: time(9)) == .zero)
    }
}
