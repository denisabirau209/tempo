import Foundation

/// Why this copy of Tempo was launched. Only `.app` may track apps and use the
/// real database; Xcode also launches the app for unit tests and for Previews.
enum LaunchMode: Equatable {
    case app
    case unitTests
    case previews

    static var current: LaunchMode {
        detect(environment: ProcessInfo.processInfo.environment)
    }

    static func detect(environment: [String: String]) -> LaunchMode {
        // Xcode sets this variable (sometimes to an empty string) in the unit test host.
        if environment["XCTestConfigurationFilePath"] != nil {
            return .unitTests
        }
        if environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            return .previews
        }
        return .app
    }
}
