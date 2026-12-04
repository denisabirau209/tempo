import Foundation

/// Processes that are not work apps. Tempo creates no sessions for them.
/// To change what is ignored, edit `systemBundleIDs` (matched by bundle ID).
enum IgnoredApps {
    static let systemBundleIDs: Set<String> = [
        "com.apple.loginwindow",            // lock screen and login window
        "com.apple.notificationcenterui",   // Notification Centre and widgets
        "com.apple.UserNotificationCenter", // system alert dialogs
        "com.apple.ScreenSaver.Engine",     // screensaver
        "com.apple.SecurityAgent",          // password and authorization prompts
        "com.apple.coreservices.uiagent",   // "Are you sure you want to open…" dialogs
        "com.apple.controlcenter",          // Control Centre
        "com.apple.Spotlight",              // Spotlight search
        "com.apple.dock",                   // Dock, Launchpad and Mission Control
        "com.apple.systemuiserver",         // menu bar extras
        "com.apple.WindowManager",          // Stage Manager
    ]

    /// The system list plus Tempo itself.
    static var bundleIDs: Set<String> {
        var ids = systemBundleIDs
        if let own = Bundle.main.bundleIdentifier {
            ids.insert(own)
        }
        return ids
    }
}
