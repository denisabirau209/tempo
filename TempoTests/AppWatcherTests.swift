import AppKit
import Testing
@testable import Tempo

/// We post the notifications ourselves, through a center separate from the system's.
@MainActor
struct AppWatcherTests {
    let center = NotificationCenter()

    @Test func invisibleCharactersAreRemovedFromName() {
        #expect(ActiveApp.cleanName("\u{200E}WhatsApp") == "WhatsApp")
        #expect(ActiveApp.cleanName("Visual Studio Code") == "Visual Studio Code")
    }

    @Test func forwardsNotificationsOnlyWhileRunning() {
        let distributed = NotificationCenter()
        let watcher = AppWatcher(workspaceCenter: center, distributedCenter: distributed)
        var activated: [ActiveApp] = []
        var events: [String] = []
        watcher.onActivate = { activated.append($0) }
        watcher.onPause = { events.append("pause \($0)") }
        watcher.onResume = { reason, _ in events.append("resume \(reason)") }

        func postAll() {
            center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil,
                        userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current])
            center.post(name: NSWorkspace.willSleepNotification, object: nil)
            center.post(name: NSWorkspace.didWakeNotification, object: nil)
            center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
            center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
            center.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
            center.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
            distributed.post(name: AppWatcher.screenLocked, object: nil)
            distributed.post(name: AppWatcher.screenUnlocked, object: nil)
            distributed.post(name: AppWatcher.screensaverStarted, object: nil)
            distributed.post(name: AppWatcher.screensaverStopped, object: nil)
        }

        watcher.start()
        watcher.start() // must not duplicate notifications
        postAll()
        #expect(activated == [ActiveApp(.current)])
        #expect(events == [
            "pause systemSleep", "resume systemSleep",
            "pause displaySleep", "resume displaySleep",
            "pause sessionInactive", "resume sessionInactive",
            "pause screenLocked", "resume screenLocked",
            "pause screensaver", "resume screensaver",
        ])

        watcher.stop()
        postAll()
        #expect(activated.count == 1)
        #expect(events.count == 10)
    }
}
