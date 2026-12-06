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

    private func total(_ name: String, minutes: Int, seconds: Int = 0) -> AppTotal {
        AppTotal(bundleID: "test.\(name)", appName: name, duration: .seconds(minutes * 60 + seconds))
    }

    @Test func dayTotalAddsUpAllApps() {
        let totals = [total("CLion", minutes: 120), total("Figma", minutes: 90),
                      total("Safari", minutes: 15)]
        let summary = stats.summary(of: totals)
        #expect(summary.total == .seconds((120 + 90 + 15) * 60))
        #expect(summary.total.shortText == "3h 45m")
    }

    @Test func dayTotalFromSessions() {
        let sessions = [
            session(Apps.clion, time(9), time(11)),
            session(Apps.figma, time(11), time(12, 30)),
            session(Apps.clion, time(13), nil),
        ]
        let summary = stats.summary(of: stats.totalsToday(sessions: sessions, now: time(13, 15)))
        #expect(summary.total.shortText == "3h 45m")
        #expect(summary.shown.map(\.appName) == ["CLion", "Figma"])
    }

    @Test func appsUnderOneMinuteAreHiddenButCounted() {
        let totals = [total("CLion", minutes: 30), total("Finder", minutes: 1),
                      total("Preview", minutes: 0, seconds: 59)]
        let summary = stats.summary(of: totals)
        #expect(summary.shown.map(\.appName) == ["CLion", "Finder"])
        #expect(summary.moreCount == 0)
        #expect(summary.total == .seconds(31 * 60 + 59))
    }

    @Test func atMostEightAppsAreListed() {
        let totals = (1...11).reversed().map { total("App\($0)", minutes: $0) }
            + [total("Short", minutes: 0, seconds: 30)]
        let summary = stats.summary(of: totals)
        #expect(summary.shown.map(\.appName) == (4...11).reversed().map { "App\($0)" })
        // App1, App2, App3; the 30-second app is hidden, not counted as "more".
        #expect(summary.moreCount == 3)
    }

    @Test func emptyDay() {
        let summary = stats.summary(of: [])
        #expect(summary == DaySummary(total: .zero, shown: [], moreCount: 0, categories: []))
    }

    // MARK: - Categories

    private func app(_ bundleID: String, _ name: String, minutes: Int) -> AppTotal {
        AppTotal(bundleID: bundleID, appName: name, duration: .seconds(minutes * 60))
    }

    @Test func categoryTotalsAddUpAndSortDescending() {
        let totals = [
            app("com.jetbrains.CLion", "CLion", minutes: 110),
            app("com.figma.Desktop", "Figma", minutes: 65),
            app("com.jetbrains.pycharm", "PyCharm", minutes: 20),
            app("com.apple.Safari", "Safari", minutes: 12),
            app("com.apple.Notes", "Notes", minutes: 8),
        ]
        let categories = stats.categoryTotals(of: totals, rules: CategoryRules.defaults)
        #expect(categories == [
            CategoryTotal(category: .university, duration: .seconds(130 * 60)),
            CategoryTotal(category: .design, duration: .seconds(65 * 60)),
            CategoryTotal(category: .uncategorized, duration: .seconds(20 * 60)),
        ])
        #expect(categories.map { "\($0.category.name) \($0.duration.shortText)" }
            .joined(separator: " · ") == "University 2h 10m · Design 1h 5m · Uncategorized 20m")
    }

    @Test func withoutRulesEverythingIsUncategorized() {
        let totals = [app("com.jetbrains.CLion", "CLion", minutes: 30), app("com.figma.Desktop", "Figma", minutes: 10)]
        #expect(stats.categoryTotals(of: totals, rules: [:]) == [
            CategoryTotal(category: .uncategorized, duration: .seconds(40 * 60)),
        ])
    }

    @Test func equalCategoriesKeepTheirDeclaredOrder() {
        let rules: [String: AppCategory] = ["a": .personal, "b": .design]
        let totals = [app("a", "A", minutes: 10), app("b", "B", minutes: 10)]
        #expect(stats.categoryTotals(of: totals, rules: rules).map(\.category) == [.design, .personal])
    }

    @Test func summaryHidesCategoriesUnderAMinuteButCountsThem() {
        let totals = [
            app("com.jetbrains.CLion", "CLion", minutes: 30),
            AppTotal(bundleID: "com.figma.Desktop", appName: "Figma", duration: .seconds(40)),
        ]
        let summary = stats.summary(of: totals, rules: CategoryRules.defaults)
        #expect(summary.categories.map(\.category) == [.university])
        #expect(summary.total == .seconds(30 * 60 + 40))
    }

    @Test func categoriesOfAWholeDayFromSessions() {
        let sessions = [
            session(Apps.clion, time(9), time(11)),
            session(Apps.figma, time(11), time(12)),
            session(ActiveApp(name: "Safari", bundleID: "com.apple.Safari"), time(12), nil),
        ]
        let totals = stats.totalsToday(sessions: sessions, now: time(12, 30))
        #expect(stats.summary(of: totals, rules: CategoryRules.defaults).categories == [
            CategoryTotal(category: .university, duration: .seconds(2 * 3600)),
            CategoryTotal(category: .design, duration: .seconds(3600)),
            CategoryTotal(category: .uncategorized, duration: .seconds(30 * 60)),
        ])
    }
}
