import Foundation
import SwiftData

/// A continuous period spent in a single app. Persisted with SwiftData.
@Model
final class Session {
    var appName: String
    var bundleID: String
    var start: Date
    /// `nil` while the session is still in progress.
    var end: Date?
    /// The last moment we know the session was in progress. If Tempo is force
    /// quit, the session is closed at this time on the next launch.
    var lastSeen: Date

    init(appName: String, bundleID: String, start: Date, end: Date? = nil) {
        self.appName = appName
        self.bundleID = bundleID
        self.start = start
        self.end = end
        self.lastSeen = end ?? start
    }

    func close(at moment: Date) {
        end = moment
        lastSeen = moment
    }

    /// Session duration up to `moment`. A finished session stops growing at `end`.
    func duration(until moment: Date) -> Duration {
        let effectiveEnd = min(end ?? moment, moment)
        return .seconds(max(0, effectiveEnd.timeIntervalSince(start)))
    }
}
