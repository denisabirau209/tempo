import Foundation

/// The total for one app in one day.
struct AppTotal: Equatable, Identifiable {
    let bundleID: String
    let appName: String
    let duration: Duration

    var id: String { bundleID }
}

/// The total for one category in one day, with the apps that make it up.
struct CategoryTotal: Equatable, Identifiable {
    let category: AppCategory
    /// All of the category's time, including apps too short to be listed.
    let duration: Duration
    /// The category's apps, longest first.
    let apps: [AppTotal]

    var id: AppCategory { category }
}

/// What the menu shows for one day.
struct DaySummary: Equatable {
    /// All tracked time, including apps and categories too short to be listed.
    let total: Duration
    /// Categories at least `minimum` long, longest first, each listing only
    /// its apps that are at least `minimum` long.
    let categories: [CategoryTotal]
}

struct StatsCalculator {
    var calendar: Calendar = .current

    /// Today's totals (from midnight to `now`), in descending order.
    func totalsToday(sessions: [Session], now: Date) -> [AppTotal] {
        totals(sessions: sessions, from: calendar.startOfDay(for: now), to: now, now: now)
    }

    /// Totals between `from` and `to`, in descending order. Sessions are cut at
    /// both ends, so a session that crosses midnight counts in each day only for
    /// its part of that day. Sessions still in progress count until `now`.
    func totals(sessions: [Session], from: Date, to: Date, now: Date) -> [AppTotal] {
        var durations: [String: Duration] = [:]
        var names: [String: String] = [:]

        for session in sessions {
            let start = max(session.start, from)
            let end = min(session.end ?? now, now, to)
            guard end > start else { continue }

            durations[session.bundleID, default: .zero] += .seconds(end.timeIntervalSince(start))
            names[session.bundleID] = session.appName
        }

        return durations
            .map { AppTotal(bundleID: $0.key, appName: names[$0.key] ?? $0.key, duration: $0.value) }
            .sorted(by: Self.longestFirst)
    }

    /// Groups app totals by category, longest category first. Apps without a
    /// rule in `rules` (bundle ID → category) count as Uncategorized.
    func categoryTotals(of totals: [AppTotal], rules: [String: AppCategory]) -> [CategoryTotal] {
        let groups = Dictionary(grouping: totals) { rules[$0.bundleID] ?? .uncategorized }
        let order = AppCategory.allCases
        return groups
            .map { category, apps in
                CategoryTotal(
                    category: category,
                    duration: apps.reduce(.zero) { $0 + $1.duration },
                    apps: apps.sorted(by: Self.longestFirst))
            }
            .sorted {
                // Break ties in the order the categories are declared.
                $0.duration == $1.duration
                    ? order.firstIndex(of: $0.category)! < order.firstIndex(of: $1.category)!
                    : $0.duration > $1.duration
            }
    }

    /// What the menu shows: the day's total, and the categories and apps that
    /// are at least `minimum` long. Shorter ones still count in the totals.
    func summary(
        of totals: [AppTotal],
        rules: [String: AppCategory] = [:],
        minimum: Duration = .seconds(60)
    ) -> DaySummary {
        let categories = categoryTotals(of: totals, rules: rules)
            .filter { $0.duration >= minimum }
            .map { category in
                CategoryTotal(
                    category: category.category,
                    duration: category.duration,
                    apps: category.apps.filter { $0.duration >= minimum })
            }
        return DaySummary(total: totals.reduce(.zero) { $0 + $1.duration }, categories: categories)
    }

    /// Longest first; ties in alphabetical order, so the list order stays stable.
    nonisolated private static func longestFirst(_ a: AppTotal, _ b: AppTotal) -> Bool {
        a.duration == b.duration ? a.appName < b.appName : a.duration > b.duration
    }
}
