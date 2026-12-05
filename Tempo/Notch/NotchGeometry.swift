import CoreGraphics

/// Where the notch is on a screen, and where the notch window goes.
///
/// Pure logic: it gets plain numbers (read from NSScreen elsewhere), so tests
/// can describe any screen without a real Mac attached.
///
/// Coordinates are macOS screen coordinates: the origin is the bottom-left
/// corner of the main screen and Y grows upwards, so "the top of the screen"
/// is `screenFrame.maxY`, not 0.
struct NotchGeometry: Equatable {
    /// The whole screen, in global screen coordinates.
    var screenFrame: CGRect
    /// Height of the strip at the top that content should avoid (the notch height on a notched screen, otherwise 0).
    var safeAreaTop: CGFloat
    /// Width of the usable menu bar area left of the notch (nil without a notch).
    var leftAreaWidth: CGFloat?
    /// Width of the usable menu bar area right of the notch (nil without a notch).
    var rightAreaWidth: CGFloat?

    /// The notch itself, in global screen coordinates; nil if the screen has no notch.
    var notchFrame: CGRect? {
        guard safeAreaTop > 0, let left = leftAreaWidth, let right = rightAreaWidth else { return nil }
        // The notch is centred on the screen, but macOS may report the two areas
        // a point apart (663 and 664 on a 14" MacBook Pro), so the notch would
        // seem to start a point too early. Measuring both sides from the wider
        // area gives the narrower notch, which never sticks out past the real one.
        let width = screenFrame.width - 2 * max(left, right)
        guard width > 0 else { return nil }
        return CGRect(
            x: screenFrame.midX - width / 2,
            y: screenFrame.maxY - safeAreaTop, // glued to the top: Y grows upwards
            width: width,
            height: safeAreaTop)
    }

    var hasNotch: Bool { notchFrame != nil }

    var notchSize: CGSize? { notchFrame?.size }

    /// The window over the notch, optionally wider by `sideExtension` points
    /// on each side (kept inside the screen); nil if the screen has no notch.
    func panelFrame(sideExtension: CGFloat = 0) -> CGRect? {
        guard let notch = notchFrame else { return nil }
        let wider = notch.insetBy(dx: -max(sideExtension, 0), dy: 0)
        return wider.intersection(screenFrame)
    }
}
