import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Tracking; the menu bar menu reads its tracker through this too.
    let controller = AppController()
    let notch = NotchController(debugOutline: false)

    func applicationDidFinishLaunching(_ notification: Notification) {
        switch controller.role {
        case .tracking:
            controller.start()
            notch.start()
        case .developerTool:
            break // unit tests or Xcode Previews: don't track real apps or show windows
        case .duplicate:
            print("[Tempo] Another copy of Tempo is already running. Quit it first; this copy will quit now.")
            NSApplication.shared.terminate(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard controller.role == .tracking else { return }
        notch.stop()
        controller.stop()
    }
}
