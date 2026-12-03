import Foundation

/// Where the code gets the current time from. Tracker receives an AppClock
/// from outside so that tests can control the time.
protocol AppClock {
    var now: Date { get }
}

/// The real clock, used by the app.
struct SystemClock: AppClock {
    var now: Date { Date() }
}
