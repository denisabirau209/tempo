import AppKit

/// An invisible, click-through window that sits over the notch.
final class NotchPanel: NSPanel {
    init(frame: CGRect) {
        super.init(
            contentRect: frame,
            // No title bar or border; showing it never makes Tempo the active app.
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)

        // Transparent: only what the content draws is visible.
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false

        // Above the menu bar, so it can cover the notch area.
        level = .statusBar
        // On every Space and in full-screen apps; it doesn't slide when switching
        // Spaces and stays out of ⌘` window cycling.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        // Clicks pass through to whatever is underneath.
        ignoresMouseEvents = true
        isMovable = false
        // Panels hide when their app is not active by default, and Tempo is never active.
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    // Never takes keyboard focus away from the app the user is working in.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
