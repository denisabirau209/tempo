import Foundation
import Testing
@testable import Tempo

@MainActor
struct LaunchTests {
    @Test func detectsUnitTestsEvenWhenVariableIsEmpty() {
        #expect(LaunchMode.detect(environment: ["XCTestConfigurationFilePath": ""]) == .unitTests)
    }

    @Test func detectsXcodePreviews() {
        #expect(LaunchMode.detect(environment: ["XCODE_RUNNING_FOR_PREVIEWS": "1"]) == .previews)
    }

    @Test func normalLaunchIsTheApp() {
        #expect(LaunchMode.detect(environment: ["HOME": "/Users/test"]) == .app)
    }

    @Test func thisTestRunIsDetectedAsUnitTests() {
        #expect(LaunchMode.current == .unitTests)
    }

    @Test func secondCopyCannotTakeTheLock() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "TempoLockTest-\(UUID().uuidString).lock")
        defer { try? FileManager.default.removeItem(at: url) }

        var first: SingleInstanceLock? = try SingleInstanceLock(url: url)
        #expect(throws: SingleInstanceLock.LockError.alreadyLocked) {
            try SingleInstanceLock(url: url)
        }

        // When the first copy goes away, the lock is free again.
        first = nil
        #expect(first == nil)
        let second = try SingleInstanceLock(url: url)
        _ = second
    }
}
