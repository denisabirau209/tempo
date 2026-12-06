import Foundation

/// The total for one app in one day.
struct AppTotal: Equatable, Identifiable {
    let bundleID: String
    let appName: String
    let duration: Duration

    var id: String { bundleID }
}

/// The total for one category in one day.
struct CategoryTotal: Equatable, Identifiable {
    let category: AppCategory
    let duration: Duration

    var id: AppCategory { category }
}

/// What the menu shows for one day.
struct DaySummary: Equatable {
    /// All tracked time, including apps too short to be listed.
    let total: Duration
    /// The longest apps, at most `limit` of them, each at least `minimum` long.
    let shown: [AppTotal]
    /// Apps long enough to be listed that did not fit within `limit`.
    let moreCount: Int
    /// Categories at least `minimum` long, longest first.
    let categories: [CategoryTotal]
}

struct StatsCalculator {
    var calendar: Calendar = .current

    /// Today's totals (from midnight to `now`), in descending order.
    func totalsToday(sessions: [Session], now: Date) -> [AppTotal] {
        let dayStart = calendar.startOfDay(for: now)
        var durations: [String: Duration] = [:]
        var names: [String: String] = [:]

        for session in sessions {
            // Trim anything before midnight or after `now`.
            let start = max(session.start, dayStart)
            let end = min(session.end ?? now, now)
            guard end > start else { continue }

            durations[session.bundleID, default: .zero] += .seconds(end.timeIntervalSince(start))
            names[session.bundleID] = session.appName
        }

        return durations
            .map { AppTotal(bundleID: $0.key, appName: names[$0.key] ?? $0.key, duration: $0.value) }
            .sorted {
                // Break ties alphabetically so the list order stays stable.
                $0.duration == $1.duration ? $0.appName < $1.appName : $0.duration > $1.duration
            }
    }

    /// Adds up app totals per category, longest first. Apps without a rule in
    /// `rules` (bundle ID → category) count as Uncategorized.
    func categoryTotals(of totals: [AppTotal], rules: [String: AppCategory]) -> [CategoryTotal] {
        var durations: [AppCategory: Duration] = [:]
        for total in totals {
            durations[rules[total.bundleID] ?? .uncategorized, default: .zero] += total.duration
        }
        let order = AppCategory.allCases
        return durations
            .map { CategoryTotal(category: $0.key, duration: $0.value) }
            .sorted {
                // Break ties in the order the categories are declared.
                $0.duration == $1.duration
                    ? order.firstIndex(of: $0.category)! < order.firstIndex(of: $1.category)!
                    : $0.duration > $1.duration
            }
    }

    /// Summarizes `totals`, which must already be sorted in descending order.
    func summary(
        of totals: [AppTotal],
        rules: [String: AppCategory] = [:],
        minimum: Duration = .seconds(60),
        limit: Int = 8
    ) -> DaySummary {
        let total = totals.reduce(Duration.zero) { $0 + $1.duration }
        let listed = totals.filter { $0.duration >= minimum }
        return DaySummary(
            total: total,
            shown: Array(listed.prefix(limit)),
            moreCount: max(0, listed.count - limit),
            categories: categoryTotals(of: totals, rules: rules).filter { $0.duration >= minimum })
    }
}
