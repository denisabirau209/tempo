import AppKit
import SwiftUI

/// Shows the notch window on the screen that has a notch, and moves it when
/// screens change (external monitor plugged in, resolution changed, lid closed).
final class NotchController {
    /// Temporary: red so the position can be checked; black blends into the notch.
    var debugOutline: Bool {
        didSet { panel?.contentView = makeContent() }
    }
    /// Extra width on each side of the notch, for content later; 0 = exactly the notch.
    var sideExtension: CGFloat = 0 {
        didSet { reposition() }
    }

    private var panel: NotchPanel?
    private var screenObserver: NSObjectProtocol?

    init(debugOutline: Bool = true) {
        self.debugOutline = debugOutline
    }

    func start() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reposition()
            }
        }
        reposition()
    }

    func stop() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        screenObserver = nil
        panel?.orderOut(nil)
    }

    private func reposition() {
        // With an external monitor the built-in screen is not always the main
        // one, so look at every screen.
        let notched = NSScreen.screens.lazy
            .map { NotchGeometry(screen: $0) }
            .first { $0.hasNotch }

        guard let geometry = notched, let frame = geometry.panelFrame(sideExtension: sideExtension) else {
            panel?.orderOut(nil)
            log("no screen with a notch, nothing to show")
            return
        }

        let panel = self.panel ?? makePanel(frame: frame)
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        log("notch window at x \(Int(frame.minX)), y \(Int(frame.minY)), \(Int(frame.width))×\(Int(frame.height))")
    }

    private func makePanel(frame: CGRect) -> NotchPanel {
        let panel = NotchPanel(frame: frame)
        panel.contentView = makeContent()
        self.panel = panel
        return panel
    }

    private func makeContent() -> NSView {
        let view = NSHostingView(rootView: NotchContent(debugOutline: debugOutline))
        // The window decides the size, not the SwiftUI content.
        view.sizingOptions = []
        return view
    }

    private func log(_ message: String) {
        print("[Tempo \(Date.now.formatted(date: .omitted, time: .standard))] \(message)")
    }
}

/// Temporary content: the size of the window, with the bottom corners rounded
/// like the notch, so the square corners don't show past its rounded ones.
private struct NotchContent: View {
    let debugOutline: Bool

    /// Approximate: measured by eye. Too large is harmless, because the part it
    /// cuts off is hidden behind the notch anyway; too small shows red corners.
    static let bottomCornerRadius: CGFloat = 10

    var body: some View {
        UnevenRoundedRectangle(
            bottomLeadingRadius: Self.bottomCornerRadius,
            bottomTrailingRadius: Self.bottomCornerRadius)
            .fill(debugOutline ? Color.red.opacity(0.5) : Color.black)
    }
}

extension NotchGeometry {
    /// Reads the numbers NotchGeometry needs from a real screen.
    init(screen: NSScreen) {
        self.init(
            screenFrame: screen.frame,
            safeAreaTop: screen.safeAreaInsets.top,
            leftAreaWidth: screen.auxiliaryTopLeftArea?.width,
            rightAreaWidth: screen.auxiliaryTopRightArea?.width)
    }
}
