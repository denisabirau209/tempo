import Foundation
import Observation
import ServiceManagement

/// Whether macOS starts Tempo at login, as the system reports it.
enum LoginItemState: Equatable {
    /// Not registered: Tempo doesn't start at login.
    case disabled
    /// Registered and allowed: Tempo starts at login.
    case enabled
    /// Registered, but switched off in System Settings → General → Login Items.
    case requiresApproval

    init(_ status: SMAppService.Status) {
        switch status {
        case .enabled: self = .enabled
        case .requiresApproval: self = .requiresApproval
        case .notRegistered, .notFound: self = .disabled
        @unknown default: self = .disabled
        }
    }
}

/// The part of the system that handles login items. A protocol, so tests can
/// pretend to be macOS (including refusing or asking for approval).
protocol LoginItemService {
    var state: LoginItemState { get }
    func register() throws
    func unregister() throws
    func openLoginItemsSettings()
}

/// The real thing: Tempo itself as a login item (macOS 13+).
struct SystemLoginItemService: LoginItemService {
    var state: LoginItemState { LoginItemState(SMAppService.mainApp.status) }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
    func openLoginItemsSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// The "Launch at Login" item in the panel. It never remembers the setting
/// itself: it asks the system every time, so a change made in System Settings
/// shows up as well.
@Observable
final class LaunchAtLogin {
    private(set) var state: LoginItemState
    /// What went wrong the last time the setting was changed, if anything.
    private(set) var errorMessage: String?
    /// Run from Xcode's build folder rather than from a copy in Applications.
    let isRunningFromBuildFolder: Bool

    @ObservationIgnored private let service: LoginItemService

    init(service: LoginItemService, appPath: String) {
        self.service = service
        self.state = service.state
        // Xcode builds live in .../DerivedData/<project>/Build/Products/Debug/.
        self.isRunningFromBuildFolder = appPath.contains("/DerivedData/") || appPath.contains("/Build/Products/")
    }

    /// The checkmark: on once Tempo has asked to start at login, even if
    /// macOS still needs the user's approval (the note says so).
    var isChecked: Bool { state != .disabled }

    var needsApproval: Bool { state == .requiresApproval }

    /// A line under the item, or nil if all is well.
    var note: String? {
        if let errorMessage {
            return "Couldn't change it: \(errorMessage)"
        }
        if needsApproval {
            return "Waiting for your approval in System Settings → General → Login Items."
        }
        if isRunningFromBuildFolder {
            return "Running from Xcode: turn this on in the copy in Applications."
        }
        return nil
    }

    /// Reads the state from the system again (for example, when the panel opens).
    func refresh() {
        state = service.state
    }

    /// Turns it on if it's off, or off if it's on (or still waiting for approval).
    func toggle() {
        errorMessage = nil
        do {
            if isChecked {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }

    func openLoginItemsSettings() {
        service.openLoginItemsSettings()
    }
}
