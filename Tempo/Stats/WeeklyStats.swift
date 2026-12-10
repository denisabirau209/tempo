import Foundation

/// One day of a week report.
struct DayTotal: Equatable {
    /// Midnight at the start of the day.
    let day: Date
    let total: Duration
    /// Longest first; only categories with time that day.
    let categories: [CategoryTotal]
}

/// A category's part of the week.
struct CategoryShare: Equatable {
    let category: AppCategory
    let duration: Duration
    /// Between 0 and 1: 0.25 means 25% of the week's total.
    let share: Double
}

/// What the weekly report shows.
struct WeekReport: Equatable {
    /// Monday at midnight.
    let start: Date
    /// The next Monday at midnight (the week is `start..<end`).
    let end: Date
    /// Monday to Sunday, always 7 days; days without time (or still to come) have a zero total.
    let days: [DayTotal]
    let total: Duration
    /// Longest first.
    let categories: [CategoryShare]
    /// The previous week's total, up to the same point (see `WeeklyStats.report`).
    let previousTotal: Duration
    /// `total - previousTotal`: positive means more time than last week.
    let change: Duration
    /// The week's longest apps.
    let topApps: [AppTotal]
}

/// Weekly totals. Pure calculations: sessions, rules and "now" all come from
/// outside, so tests can use made-up data.
struct WeeklyStats {
    /// The calendar's time zone decides where days begin. Weeks always start
    /// on Monday, whatever the Mac's region says.
    let calendar: Calendar

    init(calendar: Calendar = .current) {
        var calendar = calendar
        calendar.firstWeekday = 2 // Monday
        self.calendar = calendar
    }

    /// Monday at midnight of the week that contains `date`.
    func weekStart(containing date: Date) -> Date {
        let day = calendar.startOfDay(for: date)
        // Days since Monday: weekday is 1 for Sunday, 2 for Monday, … 7 for Saturday.
        let daysSinceMonday = (calendar.component(.weekday, from: day) + 5) % 7
        return addingDays(-daysSinceMonday, to: day)
    }

    /// The report for the week that contains `date`.
    ///
    /// For the week in progress, `previousTotal` covers last week only up to
    /// the same moment (say, Monday to Wednesday 14:00), so that on a Wednesday
    /// three days aren't compared with a whole week.
    func report(
        sessions: [Session],
        weekContaining date: Date,
        now: Date,
        rules: [String: AppCategory],
        topAppsLimit: Int = 5
    ) -> WeekReport {
        let stats = StatsCalculator(calendar: calendar)
        let start = weekStart(containing: date)
        let end = addingDays(7, to: start)

        let days = (0..<7).map { offset in
            let dayStart = addingDays(offset, to: start)
            let dayEnd = addingDays(offset + 1, to: start)
            let apps = stats.totals(sessions: sessions, from: dayStart, to: dayEnd, now: now)
            return DayTotal(
                day: dayStart,
                total: apps.reduce(.zero) { $0 + $1.duration },
                categories: stats.categoryTotals(of: apps, rules: rules))
        }

        let weekApps = stats.totals(sessions: sessions, from: start, to: end, now: now)
        let total = weekApps.reduce(Duration.zero) { $0 + $1.duration }
        let categories = stats.categoryTotals(of: weekApps, rules: rules).map {
            CategoryShare(category: $0.category, duration: $0.duration, share: $0.duration / total)
        }

        // The same stretch of last week: from its Monday to the same weekday and time.
        let previousStart = addingDays(-7, to: start)
        let previousEnd = addingDays(-7, to: min(now, end))
        let previousTotal = stats.totals(sessions: sessions, from: previousStart, to: previousEnd, now: now)
            .reduce(Duration.zero) { $0 + $1.duration }

        return WeekReport(
            start: start,
            end: end,
            days: days,
            total: total,
            categories: categories,
            previousTotal: previousTotal,
            change: total - previousTotal,
            topApps: Array(weekApps.prefix(topAppsLimit)))
    }

    /// Calendar days, not 24-hour steps: the day the clocks change has 23 or 25 hours.
    private func addingDays(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date)!
    }
}
