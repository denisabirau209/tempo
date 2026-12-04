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
        let name = Self.cleanName(app.localizedName ?? app.bundleIdentifier ?? "Unknown")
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
    var onPause: ((PauseReason) -> Void)?
    /// Also receives the app that is active at resume time, if any.
    var onResume: ((PauseReason, ActiveApp?) -> Void)?

    // Screen lock and screensaver have no public NSWorkspace notification; macOS
    // announces them through these distributed notifications instead.
    static let screenLocked = Notification.Name("com.apple.screenIsLocked")
    static let screenUnlocked = Notification.Name("com.apple.screenIsUnlocked")
    static let screensaverStarted = Notification.Name("com.apple.screensaver.didstart")
    static let screensaverStopped = Notification.Name("com.apple.screensaver.didstop")

    private static let workspacePauses: [Notification.Name: PauseReason] = [
        NSWorkspace.willSleepNotification: .systemSleep,
        NSWorkspace.screensDidSleepNotification: .displaySleep,
        NSWorkspace.sessionDidResignActiveNotification: .sessionInactive,
    ]
    private static let workspaceResumes: [Notification.Name: PauseReason] = [
        NSWorkspace.didWakeNotification: .systemSleep,
        NSWorkspace.screensDidWakeNotification: .displaySleep,
        NSWorkspace.sessionDidBecomeActiveNotification: .sessionInactive,
    ]
    private static let distributedPauses: [Notification.Name: PauseReason] = [
        screenLocked: .screenLocked,
        screensaverStarted: .screensaver,
    ]
    private static let distributedResumes: [Notification.Name: PauseReason] = [
        screenUnlocked: .screenLocked,
        screensaverStopped: .screensaver,
    ]

    private let workspaceCenter: NotificationCenter
    private let distributedCenter: NotificationCenter

    /// Both centers can be replaced in tests. NSWorkspace notifications are NOT
    /// posted to `NotificationCenter.default`, but to NSWorkspace's own center.
    init(workspaceCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
         distributedCenter: NotificationCenter = DistributedNotificationCenter.default()) {
        self.workspaceCenter = workspaceCenter
        self.distributedCenter = distributedCenter
        super.init()
    }

    var frontmostApp: ActiveApp? {
        NSWorkspace.shared.frontmostApplication.map { ActiveApp($0) }
    }

    func start() {
        stop() // so a second start() doesn't duplicate notifications
        workspaceCenter.addObserver(self, selector: #selector(appDidActivate(_:)),
                                    name: NSWorkspace.didActivateApplicationNotification, object: nil)
        for name in Array(Self.workspacePauses.keys) + Array(Self.workspaceResumes.keys) {
            observe(name, on: workspaceCenter)
        }
        for name in Array(Self.distributedPauses.keys) + Array(Self.distributedResumes.keys) {
            observe(name, on: distributedCenter)
        }
    }

    func stop() {
        workspaceCenter.removeObserver(self)
        distributedCenter.removeObserver(self)
    }

    private func observe(_ name: Notification.Name, on center: NotificationCenter) {
        if let distributed = center as? DistributedNotificationCenter {
            // By default, distributed notifications wait until the app becomes
            // active. Tempo is never the active app, so ask for them right away.
            distributed.addObserver(self, selector: #selector(pauseOrResume(_:)), name: name,
                                    object: nil, suspensionBehavior: .deliverImmediately)
        } else {
            center.addObserver(self, selector: #selector(pauseOrResume(_:)), name: name, object: nil)
        }
    }

    @objc private func appDidActivate(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication else { return }
        onActivate?(ActiveApp(app))
    }

    @objc private func pauseOrResume(_ notification: Notification) {
        let name = notification.name
        if let reason = Self.workspacePauses[name] ?? Self.distributedPauses[name] {
            onPause?(reason)
        } else if let reason = Self.workspaceResumes[name] ?? Self.distributedResumes[name] {
            onResume?(reason, frontmostApp)
        }
    }
}
