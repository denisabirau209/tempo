import Foundation
import SwiftData
import Testing
@testable import Tempo

@MainActor
struct TrackerTests {
    let clock = FakeClock(time(10))
    let idle = FakeIdleTime()
    let container: ModelContainer
    let tracker: Tracker
    let stats = StatsCalculator(calendar: testCalendar)

    init() throws {
        container = try SessionDatabase.makeContainer(inMemory: true)
        tracker = Tracker(clock: clock, context: ModelContext(container), idleSource: idle)
    }

    private func totals() -> [AppTotal] {
        totals(of: tracker)
    }

    private func totals(of tracker: Tracker) -> [AppTotal] {
        let dayStart = testCalendar.startOfDay(for: clock.now)
        return stats.totalsToday(sessions: tracker.sessions(since: dayStart), now: clock.now)
    }

    private func allSessions() -> [Session] {
        tracker.sessions(since: .distantPast)
    }

    /// "Restarts" Tempo: a new Tracker on top of the same database.
    private func restartedTracker() -> Tracker {
        Tracker(clock: clock, context: ModelContext(container), idleSource: idle)
    }

    /// Moves the clock to `moment`, with the last input `idleMinutes` before it.
    private func at(_ moment: Date, idleFor idleMinutes: Double = 0) {
        clock.now = moment
        idle.secondsSinceLastInput = idleMinutes * 60
    }

    @Test func clionThenFigma() {
        tracker.appActivated(Apps.clion)
        clock.now = time(11)
        tracker.appActivated(Apps.figma)
        clock.now = time(11, 30)
        tracker.stop()

        #expect(totals() == [
            AppTotal(bundleID: Apps.clion.bundleID, appName: "CLion", duration: .seconds(3600)),
            AppTotal(bundleID: Apps.figma.bundleID, appName: "Figma", duration: .seconds(1800)),
        ])
    }

    @Test func sameAppTwiceIsOneSession() {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 20)
        tracker.appActivated(Apps.clion)

        #expect(allSessions().count == 1)
        #expect(tracker.current?.start == time(10))
    }

    @Test func sleepTimeIsNotCounted() {
        tracker.appActivated(Apps.clion)
        clock.now = time(12)
        tracker.pause(.systemSleep)
        #expect(tracker.current == nil)
        clock.now = time(13)
        tracker.resume(.systemSleep, activeApp: Apps.clion)
        clock.now = time(13, 30)

        // 10:00–12:00 and 13:00–13:30, without the hour of sleep.
        #expect(allSessions().count == 2)
        #expect(totals().map(\.duration) == [.seconds(2 * 3600 + 1800)])
    }

    @Test func activationDuringSleepIsIgnored() {
        tracker.appActivated(Apps.clion)
        clock.now = time(12)
        tracker.pause(.systemSleep)
        clock.now = time(12, 10)
        tracker.appActivated(Apps.figma)
        clock.now = time(13)
        tracker.resume(.systemSleep, activeApp: Apps.clion)

        #expect(totals().map(\.appName) == ["CLion"])
        #expect(totals().map(\.duration) == [.seconds(2 * 3600)])
    }

    @Test func wakeWithoutAnyKnownAppStartsNothing() {
        tracker.pause(.systemSleep)
        tracker.resume(.systemSleep, activeApp: nil)
        #expect(tracker.current == nil)

        // Tracking still works afterwards.
        tracker.appActivated(Apps.figma)
        #expect(tracker.current?.appName == "Figma")
    }

    @Test func lockedScreenTimeIsNotCounted() {
        tracker.appActivated(Apps.clion)
        clock.now = time(12)
        tracker.pause(.screenLocked)
        clock.now = time(12, 40)
        tracker.resume(.screenLocked, activeApp: Apps.clion)
        clock.now = time(13)

        // 10:00–12:00 and 12:40–13:00, without the 40 locked minutes.
        #expect(totals().map(\.duration) == [.seconds(2 * 3600 + 20 * 60)])
    }

    @Test func overlappingPausesResumeOnlyWhenAllEnd() {
        tracker.appActivated(Apps.clion)
        clock.now = time(12)
        tracker.pause(.screensaver)
        tracker.pause(.displaySleep)
        clock.now = time(12, 30)
        // The display wakes, but the screensaver is still running.
        tracker.resume(.displaySleep, activeApp: Apps.clion)
        #expect(tracker.current == nil)
        clock.now = time(12, 40)
        tracker.resume(.screensaver, activeApp: Apps.clion)
        #expect(tracker.current?.start == time(12, 40))
    }

    @Test func unlockEndsScreenPausesWhoseEndWasMissed() {
        tracker.appActivated(Apps.clion)
        clock.now = time(12)
        tracker.pause(.screensaver)
        tracker.pause(.screenLocked)
        clock.now = time(12, 40)
        // Only the unlock arrives; the user is clearly back.
        tracker.resume(.screenLocked, activeApp: Apps.figma)
        #expect(tracker.current?.appName == "Figma")
        #expect(tracker.current?.start == time(12, 40))
    }

    @Test func unlockDoesNotEndSystemSleep() {
        tracker.appActivated(Apps.clion)
        tracker.pause(.systemSleep)
        tracker.pause(.screenLocked)
        tracker.resume(.screenLocked, activeApp: Apps.clion)
        #expect(tracker.isPaused)
        #expect(tracker.current == nil)
    }

    @Test func resumeFallsBackToAppActivatedDuringPause() {
        tracker.appActivated(Apps.clion)
        clock.now = time(12)
        tracker.pause(.screenLocked)
        // The app is reactivated just before the unlock notification arrives,
        // and macOS can't tell us the frontmost app at that moment.
        tracker.appActivated(Apps.figma)
        clock.now = time(12, 40)
        tracker.resume(.screenLocked, activeApp: nil)
        #expect(tracker.current?.appName == "Figma")
        #expect(tracker.current?.start == time(12, 40))
    }

    @Test func ignoredProcessBetweenTwoApps() {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 30)
        tracker.appActivated(Apps.notificationCentre)
        clock.now = time(10, 35)
        tracker.appActivated(Apps.figma)
        clock.now = time(11)

        // CLion stops at 10:30 instead of stretching over Notification Centre.
        #expect(totals() == [
            AppTotal(bundleID: Apps.clion.bundleID, appName: "CLion", duration: .seconds(30 * 60)),
            AppTotal(bundleID: Apps.figma.bundleID, appName: "Figma", duration: .seconds(25 * 60)),
        ])
        #expect(allSessions().allSatisfy { $0.bundleID != Apps.notificationCentre.bundleID })
    }

    @Test func returningAfterIgnoredProcessStartsNewSession() {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 30)
        tracker.appActivated(Apps.notificationCentre)
        clock.now = time(10, 35)
        tracker.appActivated(Apps.clion)

        #expect(allSessions().count == 2)
        #expect(totals().map(\.duration) == [.seconds(30 * 60)])
    }

    @Test func unlockSkipsLoginWindowAndUsesLastWorkApp() {
        tracker.appActivated(Apps.clion)
        clock.now = time(12)
        tracker.pause(.screenLocked)
        tracker.appActivated(Apps.loginWindow)
        clock.now = time(12, 40)
        tracker.resume(.screenLocked, activeApp: Apps.loginWindow)

        #expect(tracker.current?.appName == "CLion")
        #expect(tracker.current?.start == time(12, 40))
    }

    @Test func tempoItselfIsIgnored() {
        let tempo = ActiveApp(name: "Tempo", bundleID: "com.denisabirau.Tempo")
        #expect(IgnoredApps.bundleIDs.contains(tempo.bundleID))
        #expect(IgnoredApps.bundleIDs.isSuperset(of: [
            "com.apple.loginwindow", "com.apple.notificationcenterui",
            "com.apple.UserNotificationCenter",
        ]))

        tracker.appActivated(tempo)
        #expect(tracker.current == nil)
        #expect(allSessions().isEmpty)
    }

    @Test func currentSessionIsIncluded() {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 45)

        #expect(tracker.current != nil)
        #expect(totals().map(\.duration) == [.seconds(45 * 60)])
    }

    @Test func sessionsSurviveRestart() {
        tracker.appActivated(Apps.clion)
        clock.now = time(11)
        tracker.stop()

        clock.now = time(15)
        #expect(totals(of: restartedTracker()).map(\.duration) == [.seconds(3600)])
    }

    @Test func forcedQuitClosesSessionAtLastHeartbeat() {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 30)
        tracker.heartbeat()
        // No stop(), as in a force quit. Relaunch four and a half hours later.
        clock.now = time(15)

        #expect(totals(of: restartedTracker()).map(\.duration) == [.seconds(30 * 60)])
    }

    @Test func fetchKeepsSessionsThatCrossMidnight() {
        clock.now = time(10)
        tracker.appActivated(Apps.figma)
        clock.now = time(11)
        tracker.stop()
        clock.now = time(23)
        tracker.appActivated(Apps.clion)
        clock.now = time(0, 40, day: 2)

        // In progress across midnight, then finished: 40 minutes today either way.
        #expect(totals().map(\.appName) == ["CLion"])
        #expect(totals().map(\.duration) == [.seconds(40 * 60)])
        tracker.stop()
        #expect(totals().map(\.duration) == [.seconds(40 * 60)])
        #expect(tracker.sessions(since: time(0, day: 2)).count == 1)
    }

    // MARK: - Saving progress and recovering after a forced quit

    @Test func heartbeatSavesProgressToTheDatabase() throws {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 4)
        tracker.heartbeat()

        // A fresh context only sees what was actually saved.
        let saved = try ModelContext(container).fetch(FetchDescriptor<Session>())
        #expect(saved.count == 1)
        #expect(saved.first?.lastSeen == time(10, 4))
        #expect(saved.first?.end == nil)
    }

    @Test func sessionIsSavedAsSoonAsItStarts() throws {
        tracker.appActivated(Apps.clion)
        let saved = try ModelContext(container).fetch(FetchDescriptor<Session>())
        #expect(saved.map(\.appName) == ["CLion"])
    }

    @Test func timeWhileTempoWasStoppedIsNotCounted() {
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 4)
        tracker.heartbeat()

        // Killed at about 10:04, relaunched at 10:30 with CLion still in front.
        clock.now = time(10, 30)
        let relaunched = restartedTracker()
        relaunched.appActivated(Apps.clion)
        clock.now = time(10, 40)

        // 10:00–10:04 and 10:30–10:40; the 26 minutes in between don't count.
        #expect(totals(of: relaunched).map(\.duration) == [.seconds(14 * 60)])
    }

    @Test func recoveryLeavesFinishedSessionsAlone() {
        tracker.appActivated(Apps.figma)
        clock.now = time(10, 20)
        tracker.appActivated(Apps.clion)
        clock.now = time(10, 25)
        tracker.heartbeat()

        clock.now = time(12)
        let totalsAfterRestart = totals(of: restartedTracker())
        #expect(totalsAfterRestart.map(\.appName) == ["Figma", "CLion"])
        #expect(totalsAfterRestart.map(\.duration) == [.seconds(20 * 60), .seconds(5 * 60)])
    }

    @Test func recoveryWorksWithDatabaseOnDisk() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "TempoDiskTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let configuration = ModelConfiguration(url: folder.appending(path: "Test.store"))

        do {
            let firstRun = try ModelContainer(for: Session.self, configurations: configuration)
            let firstTracker = Tracker(clock: clock, context: ModelContext(firstRun))
            firstTracker.appActivated(Apps.clion)
            clock.now = time(10, 4)
            firstTracker.heartbeat()
            // No stop(): the first run is "killed" here.
        }

        clock.now = time(10, 30)
        let secondRun = try ModelContainer(for: Session.self, configurations: configuration)
        let secondTracker = Tracker(clock: clock, context: ModelContext(secondRun))
        let sessions = secondTracker.sessions(since: .distantPast)
        #expect(sessions.count == 1)
        #expect(sessions.first?.end == time(10, 4))
    }

    // MARK: - Idle pause

    @Test func tenIdleMinutesCountOnlyUntilTheLastInput() {
        tracker.appActivated(Apps.clion)
        at(time(10, 20))
        #expect(tracker.checkIdle(activeApp: Apps.clion) == nil)

        // The last input was at 10:20; at 10:30 that is 10 idle minutes.
        at(time(10, 30), idleFor: 10)
        #expect(tracker.checkIdle(activeApp: Apps.clion) == .wentIdle(lastInput: time(10, 20)))
        #expect(tracker.isIdle)
        #expect(tracker.current == nil)

        // Still away at 10:50: nothing changes, and the time doesn't count.
        at(time(10, 50), idleFor: 30)
        #expect(tracker.checkIdle(activeApp: Apps.clion) == nil)
        #expect(totals().map(\.duration) == [.seconds(20 * 60)])
    }

    @Test func comingBackStartsANewSessionWithTheActiveApp() {
        tracker.appActivated(Apps.clion)
        at(time(10, 30), idleFor: 10)
        tracker.checkIdle(activeApp: Apps.clion)

        // Back at 10:45, now in Figma.
        at(time(10, 45), idleFor: 0.05)
        #expect(tracker.checkIdle(activeApp: Apps.figma) == .cameBack)
        #expect(!tracker.isIdle)
        #expect(tracker.current?.appName == "Figma")
        #expect(tracker.current?.start == time(10, 45))

        at(time(11))
        #expect(totals() == [
            AppTotal(bundleID: Apps.clion.bundleID, appName: "CLion", duration: .seconds(20 * 60)),
            AppTotal(bundleID: Apps.figma.bundleID, appName: "Figma", duration: .seconds(15 * 60)),
        ])
    }

    @Test func shortBreaksAreNotIdle() {
        tracker.appActivated(Apps.clion)
        at(time(10, 10), idleFor: 4.9)
        #expect(tracker.checkIdle(activeApp: Apps.clion) == nil)
        #expect(tracker.current?.start == time(10))
    }

    @Test func idleThresholdCanBeChanged() {
        tracker.idleThreshold = 60
        tracker.appActivated(Apps.clion)
        at(time(10, 10), idleFor: 1)
        #expect(tracker.checkIdle(activeApp: Apps.clion) == .wentIdle(lastInput: time(10, 9)))
    }

    @Test func idleSessionNeverEndsBeforeItStarted() {
        // Last input at 10:00; at 10:03 an app comes to the front on its own.
        tracker.appActivated(Apps.clion)
        at(time(10, 3), idleFor: 3)
        tracker.appActivated(Apps.figma)
        at(time(10, 5), idleFor: 5)
        tracker.checkIdle(activeApp: Apps.figma)

        let figma = allSessions().first { $0.appName == "Figma" }
        #expect(figma?.end == time(10, 3))
    }

    @Test func unlockingEndsTheIdlePauseToo() {
        tracker.appActivated(Apps.clion)
        at(time(12))
        tracker.pause(.screenLocked)
        at(time(12, 5), idleFor: 5)
        tracker.checkIdle(activeApp: Apps.loginWindow)
        #expect(tracker.isIdle)

        at(time(12, 40))
        tracker.resume(.screenLocked, activeApp: Apps.clion)
        #expect(!tracker.isIdle)
        #expect(tracker.current?.start == time(12, 40))
    }

    @Test func sleepDuringIdleStillNeedsInputToResume() {
        tracker.appActivated(Apps.clion)
        at(time(10, 30), idleFor: 10)
        tracker.checkIdle(activeApp: Apps.clion)
        tracker.pause(.systemSleep)
        at(time(11), idleFor: 40)
        tracker.resume(.systemSleep, activeApp: Apps.clion)

        // Woken without anyone touching the Mac: still idle.
        #expect(tracker.isIdle)
        #expect(tracker.current == nil)
    }
}
