/// Why tracking is paused. Several reasons can overlap (for example, the
/// screensaver starts, then the screen locks), so Tracker keeps a set of them
/// and resumes only when all have ended.
enum PauseReason: Hashable, CaseIterable {
    case systemSleep
    case screenLocked
    case screensaver
    case displaySleep
    /// Another user is active (fast user switching).
    case sessionInactive
    /// No keyboard or mouse input for a while.
    case idle

    /// Ending this pause proves the user is back at the Mac, so it also ends
    /// the screen-related pauses, in case their own "end" notification is lost.
    var endsScreenPauses: Bool {
        self == .screenLocked || self == .sessionInactive
    }

    static let screenPauses: Set<PauseReason> = [.screenLocked, .screensaver, .displaySleep]
}
