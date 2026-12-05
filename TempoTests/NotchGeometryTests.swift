import CoreGraphics
import Testing
@testable import Tempo

/// Values are in points (what NSScreen reports), not pixels.
@MainActor
struct NotchGeometryTests {
    /// 14" MacBook Pro at the default resolution, measured on a Mac16,1.
    /// Approximate: other models and scaling options give other numbers.
    let macBookPro14 = NotchGeometry(
        screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        safeAreaTop: 32,
        leftAreaWidth: 663,
        rightAreaWidth: 664)

    // MARK: - Screen with a notch

    @Test func findsTheNotchOnA14InchMacBookPro() {
        #expect(macBookPro14.hasNotch)
        // 1512 − 2 × 664: measured from the wider area (the right one).
        #expect(macBookPro14.notchSize == CGSize(width: 184, height: 32))
    }

    @Test func windowIsGluedToTheTopBecauseYGrowsUpwards() throws {
        let frame = try #require(macBookPro14.panelFrame())
        // The bottom edge is 32 points below the top (982), so y is 950, not 0.
        #expect(frame == CGRect(x: 664, y: 950, width: 184, height: 32))
        #expect(frame.maxY == 982)
    }

    @Test func windowIsCentred() throws {
        let frame = try #require(macBookPro14.panelFrame())
        #expect(frame.midX == macBookPro14.screenFrame.midX)
    }

    /// The left area is reported a point narrower than the right one; trusting it
    /// put the window a point past the left edge of the real notch.
    @Test func unevenAreasDoNotMakeTheWindowStickOut() throws {
        let frame = try #require(macBookPro14.panelFrame())
        #expect(frame.minX >= 663 + 1)
        #expect(frame.maxX <= 1512 - 664)
    }

    // MARK: - Screen without a notch

    @Test func externalMonitorHasNoNotch() {
        let monitor = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            safeAreaTop: 0,
            leftAreaWidth: nil,
            rightAreaWidth: nil)
        #expect(!monitor.hasNotch)
        #expect(monitor.notchSize == nil)
        #expect(monitor.panelFrame() == nil)
        #expect(monitor.panelFrame(sideExtension: 50) == nil)
    }

    @Test func safeAreaAloneIsNotANotch() {
        let screen = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            safeAreaTop: 24,
            leftAreaWidth: nil,
            rightAreaWidth: nil)
        #expect(!screen.hasNotch)
    }

    @Test func areasThatFillTheWholeWidthAreNotANotch() {
        let screen = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 32,
            leftAreaWidth: 756,
            rightAreaWidth: 756)
        #expect(!screen.hasNotch)
    }

    // MARK: - Side extension

    @Test func sideExtensionWidensBothSidesEqually() throws {
        let frame = try #require(macBookPro14.panelFrame(sideExtension: 40))
        #expect(frame == CGRect(x: 624, y: 950, width: 264, height: 32))
    }

    @Test func negativeExtensionMeansNone() {
        #expect(macBookPro14.panelFrame(sideExtension: -30) == macBookPro14.panelFrame())
    }

    @Test func extensionStaysInsideTheScreen() throws {
        let frame = try #require(macBookPro14.panelFrame(sideExtension: 5000))
        #expect(frame == CGRect(x: 0, y: 950, width: 1512, height: 32))
    }

    // MARK: - Different screens

    /// Approximate values for other sizes and scaling options; what matters is
    /// that the notch is the gap between the two areas, glued to the top.
    @Test(arguments: [
        // 14" MacBook Pro, "More Space"
        (CGRect(x: 0, y: 0, width: 1800, height: 1169), CGFloat(38), CGFloat(808), CGFloat(808)),
        // 16" MacBook Pro, default
        (CGRect(x: 0, y: 0, width: 1728, height: 1117), CGFloat(32), CGFloat(771), CGFloat(772)),
        // 13" MacBook Air, default
        (CGRect(x: 0, y: 0, width: 1470, height: 956), CGFloat(32), CGFloat(642), CGFloat(643)),
    ])
    func notchIsTheGapBetweenTheAreas(screen: CGRect, top: CGFloat, left: CGFloat, right: CGFloat) throws {
        let geometry = NotchGeometry(
            screenFrame: screen, safeAreaTop: top, leftAreaWidth: left, rightAreaWidth: right)
        let frame = try #require(geometry.panelFrame())
        #expect(frame.minX >= left)
        #expect(frame.maxX <= screen.width - right)
        #expect(frame.width == screen.width - 2 * max(left, right))
        #expect(frame.maxY == screen.maxY)
        #expect(frame.height == top)
        #expect(frame.midX == screen.midX)
    }

    /// With an external monitor as the main screen, the built-in screen has an
    /// origin other than (0, 0): to the right of the monitor, or below it (negative Y).
    @Test(arguments: [
        CGPoint(x: 2560, y: 0),
        CGPoint(x: -1512, y: 0),
        CGPoint(x: 524, y: -982),
    ])
    func followsTheScreenWhereverItIsArranged(origin: CGPoint) throws {
        var geometry = macBookPro14
        geometry.screenFrame.origin = origin
        let frame = try #require(geometry.panelFrame())
        #expect(frame == CGRect(x: origin.x + 664, y: origin.y + 950, width: 184, height: 32))
    }
}
