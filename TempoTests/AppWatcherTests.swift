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
        let watcher = AppWatcher(center: center)
        var activated: [ActiveApp] = []
        var sleeps = 0
        var wakes = 0
        watcher.onActivate = { activated.append($0) }
        watcher.onSleep = { sleeps += 1 }
        watcher.onWake = { _ in wakes += 1 }

        func postAll() {
            center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil,
                        userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current])
            center.post(name: NSWorkspace.willSleepNotification, object: nil)
            center.post(name: NSWorkspace.didWakeNotification, object: nil)
        }

        watcher.start()
        watcher.start() // must not duplicate notifications
        postAll()
        #expect(activated == [ActiveApp(.current)])
        #expect(sleeps == 1)
        #expect(wakes == 1)

        watcher.stop()
        postAll()
        #expect(activated.count == 1)
        #expect(sleeps == 1)
        #expect(wakes == 1)
    }
}
