import CoreGraphics
import Foundation

/// How long since the user last touched the keyboard, mouse or trackpad.
/// A protocol, so tests can pretend the user has been away for any time.
protocol IdleTimeSource {
    var secondsSinceLastInput: TimeInterval { get }
}

/// Asks macOS. Needs no permission: it only gives a number of seconds,
/// not which keys were pressed.
struct SystemIdleTimeSource: IdleTimeSource {
    var secondsSinceLastInput: TimeInterval {
        // ~0 is kCGAnyInputEventType: any keyboard, mouse or trackpad event.
        // combinedSessionState also counts input from Screen Sharing.
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
}
