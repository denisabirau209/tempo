import Foundation
@testable import Tempo

/// Idle time set by the test, like FakeClock for the time of day.
@MainActor
final class FakeIdleTime: IdleTimeSource {
    var secondsSinceLastInput: TimeInterval = 0
}
