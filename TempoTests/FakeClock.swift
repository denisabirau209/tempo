import Foundation
@testable import Tempo

/// Fake clock: the time only changes when a test sets it.
@MainActor
final class FakeClock: AppClock {
    var now: Date

    init(_ now: Date) {
        self.now = now
    }
}
