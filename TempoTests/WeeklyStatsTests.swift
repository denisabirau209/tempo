import Foundation
import SwiftData
import Testing
@testable import Tempo

@MainActor
struct WeeklyStatsTests {
    let weekly = WeeklyStats(calendar: testCalendar)
    let context: ModelContext
    let rules = CategoryRules.defaults

    let clion = ActiveApp(name: "CLion", bundleID: "com.jetbrains.CLion")
    let figma = ActiveApp(name: "Figma", bundleID: "com.figma.Desktop")
    let xcode = ActiveApp(name: "Xcode", bundleID: "com.apple.dt.Xcode")
    let safari = ActiveApp(name: "Safari", bundleID: "com.apple.Safari")

    init() throws {
        context = ModelContext(try SessionDatabase.makeContainer(inMemory: true))
    }

    /// A moment in 2026, in the test time zone (Bucharest).
    private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        testCalendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func session(_ app: ActiveApp, _ start: Date, _ end: Date?) -> Session {
        let session = Session(appName: app.name, bundleID: app.bundleID, start: start, end: end)
        context.insert(session)
        return session
    }

    private func hours(_ h: Double) -> Duration { .seconds(h * 3600) }
    private func minutes(_ m: Int) -> Duration { .seconds(m * 60) }

    // MARK: - Week boundaries

    /// December 2026: Monday the 7th to Sunday the 13th, then Monday the 14th.
    @Test func weekStartsOnMonday() {
        #expect(weekly.weekStart(containing: date(12, 9, 15)) == date(12, 7))
        #expect(weekly.weekStart(containing: date(12, 7)) == date(12, 7))
        #expect(weekly.weekStart(containing: date(12, 13, 23, 59)) == date(12, 7))
        #expect(weekly.weekStart(containing: date(12, 14)) == date(12, 14))
    }

    @Test func weekStartsOnMondayEvenWhereWeeksStartOnSunday() {
        // An American Mac starts weeks on Sunday.
        var sundayFirst = testCalendar
        sundayFirst.firstWeekday = 1
        let american = WeeklyStats(calendar: sundayFirst)
        #expect(american.weekStart(containing: date(12, 13, 12)) == date(12, 7))
        #expect(american.weekStart(containing: date(12, 14, 12)) == date(12, 14))
    }

    // MARK: - A full week

    @Test func fullWeekWithMadeUpData() {
        let sessions = [
            session(clion, date(12, 7, 9), date(12, 7, 11)),     // Mon: CLion 2h
            session(figma, date(12, 8, 14), date(12, 8, 15)),    // Tue: Figma 1h
            session(clion, date(12, 9, 9), date(12, 9, 10)),     // Wed: CLion 1h
            session(xcode, date(12, 9, 10), date(12, 9, 10, 30)), //      Xcode 30m
            session(safari, date(12, 13, 20), date(12, 13, 20, 45)), // Sun: Safari 45m
        ]
        let report = weekly.report(sessions: sessions, weekContaining: date(12, 10), now: date(12, 20), rules: rules)

        #expect(report.start == date(12, 7))
        #expect(report.end == date(12, 14))
        #expect(report.days.map(\.day) == (7...13).map { date(12, $0) })
        #expect(report.days.map(\.total) == [hours(2), hours(1), hours(1.5), .zero, .zero, .zero, minutes(45)])
        #expect(report.days[2].categories.map(\.category) == [.university, .coding])
        #expect(report.days[2].categories.map(\.duration) == [hours(1), minutes(30)])
        #expect(report.days[3].categories.isEmpty)

        #expect(report.total == hours(5.25))
        #expect(report.categories.map(\.category) == [.university, .design, .uncategorized, .coding])
        #expect(report.categories.map(\.duration) == [hours(3), hours(1), minutes(45), minutes(30)])
        // 3h of 5h 15m is 4/7; the shares add up to 1.
        #expect(abs(report.categories[0].share - 4.0 / 7.0) < 1e-9)
        #expect(abs(report.categories.map(\.share).reduce(0, +) - 1) < 1e-9)

        #expect(report.topApps.map(\.appName) == ["CLion", "Figma", "Safari", "Xcode"])
        #expect(report.topApps.first?.duration == hours(3))
    }

    @Test func topAppsAreLimited() {
        let sessions = [
            session(clion, date(12, 7, 9), date(12, 7, 13)),
            session(figma, date(12, 7, 13), date(12, 7, 16)),
            session(xcode, date(12, 7, 16), date(12, 7, 18)),
            session(safari, date(12, 7, 18), date(12, 7, 19)),
        ]
        let report = weekly.report(sessions: sessions, weekContaining: date(12, 7), now: date(12, 20),
                                   rules: rules, topAppsLimit: 2)
        #expect(report.topApps.map(\.appName) == ["CLion", "Figma"])
    }

    @Test func emptyWeek() {
        let report = weekly.report(sessions: [], weekContaining: date(12, 9), now: date(12, 20), rules: rules)
        #expect(report.days.count == 7)
        #expect(report.days.allSatisfy { $0.total == .zero && $0.categories.isEmpty })
        #expect(report.total == .zero)
        #expect(report.categories.isEmpty)
        #expect(report.previousTotal == .zero)
        #expect(report.change == .zero)
        #expect(report.topApps.isEmpty)
    }

    // MARK: - Midnight

    @Test func sessionOverSundayMidnightIsSplitBetweenTwoWeeks() {
        // Sunday 13 December 23:00 to Monday 14 December 01:30.
        let sessions = [session(clion, date(12, 13, 23), date(12, 14, 1, 30))]

        let first = weekly.report(sessions: sessions, weekContaining: date(12, 13), now: date(12, 20), rules: rules)
        #expect(first.total == hours(1))
        #expect(first.days.last?.total == hours(1))

        let second = weekly.report(sessions: sessions, weekContaining: date(12, 14), now: date(12, 20), rules: rules)
        #expect(second.total == hours(1.5))
        #expect(second.days.first?.total == hours(1.5))
    }

    @Test func sessionInProgressCountsUntilNow() {
        let sessions = [session(clion, date(12, 9, 9), nil)]
        let report = weekly.report(sessions: sessions, weekContaining: date(12, 9), now: date(12, 9, 11), rules: rules)
        #expect(report.total == hours(2))
        // Days still to come are empty.
        #expect(report.days[3...].allSatisfy { $0.total == .zero })
    }

    // MARK: - Compared with last week

    @Test func moreThanLastWeekIsPositive() {
        let sessions = [
            session(clion, date(12, 1, 9), date(12, 1, 12)),  // last week: 3h
            session(clion, date(12, 8, 9), date(12, 8, 14)),  // this week: 5h
        ]
        let report = weekly.report(sessions: sessions, weekContaining: date(12, 8), now: date(12, 20), rules: rules)
        #expect(report.previousTotal == hours(3))
        #expect(report.change == hours(2))
        #expect(report.change.signedShortText == "+2h")
    }

    @Test func lessThanLastWeekIsNegative() {
        let sessions = [
            session(clion, date(12, 1, 9), date(12, 1, 14, 5)), // last week: 5h 5m
            session(clion, date(12, 8, 9), date(12, 8, 13)),    // this week: 4h
        ]
        let report = weekly.report(sessions: sessions, weekContaining: date(12, 8), now: date(12, 20), rules: rules)
        #expect(report.change == .zero - minutes(65))
        #expect(report.change.signedShortText == "−1h 5m")
    }

    @Test func weekInProgressIsComparedUpToTheSameMoment() {
        let sessions = [
            session(clion, date(12, 1, 9), date(12, 1, 11)),  // last Tuesday: 2h
            session(clion, date(12, 3, 9), date(12, 3, 12)),  // last Thursday: 3h, after "now" a week ago
            session(clion, date(12, 8, 9), date(12, 8, 10)),  // this Tuesday: 1h
        ]
        // Now is Wednesday 9 December, 12:00: compare with Monday 30 November to Wednesday 2 December, 12:00.
        let report = weekly.report(sessions: sessions, weekContaining: date(12, 9), now: date(12, 9, 12), rules: rules)
        #expect(report.previousTotal == hours(2))
        #expect(report.change == .zero - hours(1))
    }

    // MARK: - Clock changes

    /// 29 March 2026: clocks go from 03:00 to 04:00, so that Sunday has 23 hours.
    @Test func springForwardSundayHas23Hours() {
        let sessions = [session(clion, date(3, 29), date(3, 30))]
        let report = weekly.report(sessions: sessions, weekContaining: date(3, 29), now: date(4, 10), rules: rules)
        #expect(report.start == date(3, 23))
        #expect(report.days.last?.day == date(3, 29))
        #expect(report.days.last?.total == hours(23))
        // The session ends exactly at Monday midnight: nothing spills into the next week.
        #expect(report.end == date(3, 30))
    }

    /// 25 October 2026: clocks go from 04:00 back to 03:00, so that Sunday has 25 hours.
    @Test func fallBackSundayHas25Hours() {
        let sessions = [session(clion, date(10, 25), date(10, 26))]
        let report = weekly.report(sessions: sessions, weekContaining: date(10, 25), now: date(11, 10), rules: rules)
        #expect(report.days.last?.total == hours(25))
        #expect(report.total == hours(25))
    }

    @Test func sessionAcrossTheClockChangeCountsRealTime() {
        // 02:00 to 05:00 on the clock, but 03:00–04:00 never happened: 2 hours.
        let sessions = [session(clion, date(3, 29, 2), date(3, 29, 5))]
        let report = weekly.report(sessions: sessions, weekContaining: date(3, 29), now: date(4, 10), rules: rules)
        #expect(report.total == hours(2))
    }

    @Test func weekWithAClockChangeHasSevenDaysAtMidnight() {
        let report = weekly.report(sessions: [], weekContaining: date(10, 25), now: date(11, 10), rules: rules)
        #expect(report.days.map(\.day) == (19...25).map { date(10, $0) })
        #expect(report.end == date(10, 26))
    }
}
