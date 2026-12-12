import Foundation
import ServiceManagement
import Testing
@testable import Tempo

/// Pretends to be macOS: keeps a state, and can refuse or ask for approval.
@MainActor
final class FakeLoginItemService: LoginItemService {
    var state: LoginItemState
    /// What `register()` leads to; macOS asks for approval if the user switched Tempo off before.
    var stateAfterRegister: LoginItemState = .enabled
    var errorToThrow: Error?
    private(set) var openedSettings = false

    init(_ state: LoginItemState = .disabled) {
        self.state = state
    }

    func register() throws {
        if let errorToThrow { throw errorToThrow }
        state = stateAfterRegister
    }

    func unregister() throws {
        if let errorToThrow { throw errorToThrow }
        state = .disabled
    }

    func openLoginItemsSettings() {
        openedSettings = true
    }
}

private struct FakeError: LocalizedError {
    var errorDescription: String? { "Operation not permitted." }
}

@MainActor
struct LaunchAtLoginTests {
    let installedPath = "/Applications/Tempo.app"
    let xcodePath = "/Users/me/Library/Developer/Xcode/DerivedData/Tempo-abc/Build/Products/Debug/Tempo.app"

    private func launchAtLogin(_ system: FakeLoginItemService, path: String? = nil) -> LaunchAtLogin {
        LaunchAtLogin(service: system, appPath: path ?? installedPath)
    }

    // MARK: - The system's states

    @Test func offShowsNoCheckmarkAndNoNote() {
        let item = launchAtLogin(FakeLoginItemService(.disabled))
        #expect(!item.isChecked)
        #expect(item.note == nil)
    }

    @Test func onShowsACheckmarkAndNoNote() {
        let item = launchAtLogin(FakeLoginItemService(.enabled))
        #expect(item.isChecked)
        #expect(item.note == nil)
    }

    @Test func waitingForApprovalSaysWhereToApprove() {
        let item = launchAtLogin(FakeLoginItemService(.requiresApproval))
        #expect(item.isChecked)
        #expect(item.needsApproval)
        #expect(item.note == "Waiting for your approval in System Settings → General → Login Items.")
    }

    @Test(arguments: [
        (SMAppService.Status.enabled, LoginItemState.enabled),
        (.requiresApproval, .requiresApproval),
        (.notRegistered, .disabled),
        (.notFound, .disabled),
    ])
    func systemStatusesMapToStates(status: SMAppService.Status, expected: LoginItemState) {
        #expect(LoginItemState(status) == expected)
    }

    // MARK: - Clicking the item

    @Test func clickingTurnsItOnAndOff() {
        let system = FakeLoginItemService(.disabled)
        let item = launchAtLogin(system)

        item.toggle()
        #expect(system.state == .enabled)
        #expect(item.isChecked)

        item.toggle()
        #expect(system.state == .disabled)
        #expect(!item.isChecked)
    }

    @Test func turningOnCanEndUpWaitingForApproval() {
        let system = FakeLoginItemService(.disabled)
        system.stateAfterRegister = .requiresApproval
        let item = launchAtLogin(system)

        item.toggle()
        #expect(item.needsApproval)
        #expect(item.note?.contains("Login Items") == true)
    }

    @Test func clickingWhileWaitingForApprovalWithdrawsTheRequest() {
        let system = FakeLoginItemService(.requiresApproval)
        let item = launchAtLogin(system)
        item.toggle()
        #expect(system.state == .disabled)
        #expect(item.note == nil)
    }

    @Test func approvalButtonOpensSystemSettings() {
        let system = FakeLoginItemService(.requiresApproval)
        launchAtLogin(system).openLoginItemsSettings()
        #expect(system.openedSettings)
    }

    @Test func refusalIsShownAndTheStateStaysReal() {
        let system = FakeLoginItemService(.disabled)
        system.errorToThrow = FakeError()
        let item = launchAtLogin(system)

        item.toggle()
        #expect(!item.isChecked)
        #expect(item.note == "Couldn't change it: Operation not permitted.")

        // The next successful click clears the message.
        system.errorToThrow = nil
        item.toggle()
        #expect(item.isChecked)
        #expect(item.note == nil)
    }

    // MARK: - Reading the system again

    @Test func changeMadeInSystemSettingsShowsUpOnRefresh() {
        let system = FakeLoginItemService(.enabled)
        let item = launchAtLogin(system)

        // The user switches Tempo off in System Settings while the panel is closed.
        system.state = .requiresApproval
        #expect(item.state == .enabled)
        item.refresh()
        #expect(item.state == .requiresApproval)
    }

    // MARK: - Where Tempo runs from

    @Test func runningFromXcodeSaysToUseTheInstalledCopy() {
        let item = launchAtLogin(FakeLoginItemService(.disabled), path: xcodePath)
        #expect(item.isRunningFromBuildFolder)
        #expect(item.note == "Running from Xcode: turn this on in the copy in Applications.")
    }

    @Test func installedCopyIsNotTheBuildFolder() {
        #expect(!launchAtLogin(FakeLoginItemService(), path: installedPath).isRunningFromBuildFolder)
        #expect(!launchAtLogin(FakeLoginItemService(), path: "/Users/me/Applications/Tempo.app").isRunningFromBuildFolder)
    }

    @Test func approvalMattersMoreThanTheBuildFolderNote() {
        let item = launchAtLogin(FakeLoginItemService(.requiresApproval), path: xcodePath)
        #expect(item.note?.hasPrefix("Waiting for your approval") == true)
    }
}
