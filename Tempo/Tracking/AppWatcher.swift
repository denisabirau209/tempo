import AppKit

/// The bare minimum we need to know about an active app.
struct ActiveApp: Equatable {
    let name: String
    let bundleID: String

    init(name: String, bundleID: String) {
        self.name = name
        self.bundleID = bundleID
    }

    init(_ app: NSRunningApplication) {
        let name = Self.cleanName(app.localizedName ?? app.bundleIdentifier ?? "Necunoscută")
        self.name = name
        // Some programs have no bundle ID, so we identify them by name.
        self.bundleID = app.bundleIdentifier ?? name
    }

    /// Some apps (WhatsApp) have invisible characters at the start of their name.
    static func cleanName(_ name: String) -> String {
        name.trimmingCharacters(in: .controlCharacters.union(.whitespaces))
    }
}

/// Listens to macOS notifications and forwards them through the `on...` closures.
/// Doesn't keep track of time: that's Tracker's job.
final class AppWatcher: NSObject {
    var onActivate: ((ActiveApp) -> Void)?
    var onSleep: (() -> Void)?
    /// Receives the app that is active at wake time, if any.
    var onWake: ((ActiveApp?) -> Void)?

    private let center: NotificationCenter

    /// `center` can be replaced in tests. NSWorkspace notifications are NOT posted to
    /// `NotificationCenter.default`, but to NSWorkspace's own center.
    init(center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.center = center
        super.init()
    }

    var frontmostApp: ActiveApp? {
        NSWorkspace.shared.frontmostApplication.map { ActiveApp($0) }
    }

    func start() {
        stop() // so a second start() doesn't duplicate notifications
        center.addObserver(self, selector: #selector(appDidActivate(_:)),
                           name: NSWorkspace.didActivateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(willSleep(_:)),
                           name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake(_:)),
                           name: NSWorkspace.didWakeNotification, object: nil)
    }

    func stop() {
        center.removeObserver(self)
    }

    @objc private func appDidActivate(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication else { return }
        onActivate?(ActiveApp(app))
    }

    @objc private func willSleep(_ notification: Notification) {
        onSleep?()
    }

    @objc private func didWake(_ notification: Notification) {
        onWake?(frontmostApp)
    }
}
