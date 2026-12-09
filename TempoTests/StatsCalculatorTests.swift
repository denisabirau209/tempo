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

    // MARK: - Day summary

    private func app(_ bundleID: String, _ name: String, minutes: Int, seconds: Int = 0) -> AppTotal {
        AppTotal(bundleID: bundleID, appName: name, duration: .seconds(minutes * 60 + seconds))
    }

    private let clion = "com.jetbrains.CLion"
    private let pycharm = "com.jetbrains.pycharm"
    private let figma = "com.figma.Desktop"
    private let xcode = "com.apple.dt.Xcode"
    private let safari = "com.apple.Safari"

    @Test func dayTotalAddsUpAllApps() {
        let totals = [app(clion, "CLion", minutes: 120), app(figma, "Figma", minutes: 90),
                      app(safari, "Safari", minutes: 15)]
        let summary = stats.summary(of: totals, rules: CategoryRules.defaults)
        #expect(summary.total == .seconds((120 + 90 + 15) * 60))
        #expect(summary.total.shortText == "3h 45m")
    }

    @Test func emptyDay() {
        #expect(stats.summary(of: [], rules: CategoryRules.defaults) == DaySummary(total: .zero, categories: []))
    }

    // MARK: - Categories

    @Test func categoryTotalsAddUpAndSortDescending() {
        let totals = [
            app(clion, "CLion", minutes: 110),
            app(figma, "Figma", minutes: 65),
            app(pycharm, "PyCharm", minutes: 20),
            app(safari, "Safari", minutes: 12),
            app("com.apple.Notes", "Notes", minutes: 8),
        ]
        let categories = stats.categoryTotals(of: totals, rules: CategoryRules.defaults)
        #expect(categories.map(\.category) == [.university, .design, .uncategorized])
        #expect(categories.map(\.duration) == [.seconds(130 * 60), .seconds(65 * 60), .seconds(20 * 60)])
    }

    @Test func eachCategoryListsItsAppsLongestFirst() {
        let totals = [
            app(pycharm, "PyCharm", minutes: 20),
            app(xcode, "Xcode", minutes: 5),
            app(clion, "CLion", minutes: 110),
        ]
        let categories = stats.categoryTotals(of: totals, rules: CategoryRules.defaults)
        #expect(categories.map(\.category) == [.university, .coding])
        #expect(categories[0].apps.map(\.appName) == ["CLion", "PyCharm"])
        #expect(categories[1].apps.map(\.appName) == ["Xcode"])
    }

    @Test func appsWithTheSameTimeAreInAlphabeticalOrder() {
        let totals = [app(safari, "Safari", minutes: 10), app("com.apple.Notes", "Notes", minutes: 10)]
        let categories = stats.categoryTotals(of: totals, rules: [:])
        #expect(categories.first?.apps.map(\.appName) == ["Notes", "Safari"])
    }

    @Test func withoutRulesEverythingIsUncategorized() {
        let totals = [app(clion, "CLion", minutes: 30), app(figma, "Figma", minutes: 10)]
        let categories = stats.categoryTotals(of: totals, rules: [:])
        #expect(categories.map(\.category) == [.uncategorized])
        #expect(categories.first?.duration == .seconds(40 * 60))
    }

    @Test func equalCategoriesKeepTheirDeclaredOrder() {
        let rules: [String: AppCategory] = ["a": .personal, "b": .design]
        let totals = [app("a", "A", minutes: 10), app("b", "B", minutes: 10)]
        #expect(stats.categoryTotals(of: totals, rules: rules).map(\.category) == [.design, .personal])
    }

    @Test func categoriesWithoutTimeTodayAreNotShown() {
        let totals = [app(clion, "CLion", minutes: 30)]
        let summary = stats.summary(of: totals, rules: CategoryRules.defaults)
        #expect(summary.categories.map(\.category) == [.university])
    }

    @Test func categoriesUnderAMinuteAreHiddenButCounted() {
        let totals = [app(clion, "CLion", minutes: 30), app(figma, "Figma", minutes: 0, seconds: 40)]
        let summary = stats.summary(of: totals, rules: CategoryRules.defaults)
        #expect(summary.categories.map(\.category) == [.university])
        #expect(summary.total == .seconds(30 * 60 + 40))
    }

    @Test func appsUnderAMinuteAreHiddenInsideACategoryButCounted() throws {
        let totals = [
            app(clion, "CLion", minutes: 30),
            app(pycharm, "PyCharm", minutes: 1),
            app("com.jetbrains.pycharm.ce", "PyCharm CE", minutes: 0, seconds: 59),
        ]
        let summary = stats.summary(of: totals, rules: CategoryRules.defaults)
        let university = try #require(summary.categories.first)
        #expect(university.apps.map(\.appName) == ["CLion", "PyCharm"])
        #expect(university.duration == .seconds(31 * 60 + 59))
    }

    @Test func categoriesOfAWholeDayFromSessions() {
        let sessions = [
            session(Apps.clion, time(9), time(11)),
            session(Apps.figma, time(11), time(12)),
            session(ActiveApp(name: "Safari", bundleID: safari), time(12), time(13)),
            session(Apps.clion, time(13), nil),
        ]
        let totals = stats.totalsToday(sessions: sessions, now: time(13, 30))
        let summary = stats.summary(of: totals, rules: CategoryRules.defaults)
        #expect(summary.total.shortText == "4h 30m")
        #expect(summary.categories == [
            CategoryTotal(category: .university, duration: .seconds(2 * 3600 + 30 * 60), apps: [
                AppTotal(bundleID: Apps.clion.bundleID, appName: "CLion", duration: .seconds(2 * 3600 + 30 * 60)),
            ]),
            // Design and Uncategorized both have 1 hour: declared order breaks the tie.
            CategoryTotal(category: .design, duration: .seconds(3600), apps: [
                AppTotal(bundleID: Apps.figma.bundleID, appName: "Figma", duration: .seconds(3600)),
            ]),
            CategoryTotal(category: .uncategorized, duration: .seconds(3600), apps: [
                AppTotal(bundleID: safari, appName: "Safari", duration: .seconds(3600)),
            ]),
        ])
    }
}
