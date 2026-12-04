import Foundation

/// The total for one app in one day.
struct AppTotal: Equatable, Identifiable {
    let bundleID: String
    let appName: String
    let duration: Duration

    var id: String { bundleID }
}

/// What the menu shows for one day.
struct DaySummary: Equatable {
    /// All tracked time, including apps too short to be listed.
    let total: Duration
    /// The longest apps, at most `limit` of them, each at least `minimum` long.
    let shown: [AppTotal]
    /// Apps long enough to be listed that did not fit within `limit`.
    let moreCount: Int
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

    /// Summarizes `totals`, which must already be sorted in descending order.
    func summary(of totals: [AppTotal], minimum: Duration = .seconds(60), limit: Int = 8) -> DaySummary {
        let total = totals.reduce(Duration.zero) { $0 + $1.duration }
        let listed = totals.filter { $0.duration >= minimum }
        return DaySummary(
            total: total,
            shown: Array(listed.prefix(limit)),
            moreCount: max(0, listed.count - limit))
    }
}
