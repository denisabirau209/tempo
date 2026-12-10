import Testing
@testable import Tempo

@MainActor
struct DurationFormatTests {
    @Test(arguments: [
        (6900, "1h 55m"),
        (300, "5m"),
        (0, "0m"),
        (59, "0m"),
        (3599, "59m"),
        (3600, "1h"),
        (90_000, "25h"),
        (-5, "0m"),
    ])
    func shortText(seconds: Int, expected: String) {
        #expect(Duration.seconds(seconds).shortText == expected)
    }

    @Test(arguments: [
        (7800, "+2h 10m"),
        (-3900, "−1h 5m"),
        (-7200, "−2h"),
        (0, "+0m"),
        (-59, "+0m"),
        (59, "+0m"),
        (-60, "−1m"),
    ])
    func signedShortText(seconds: Int, expected: String) {
        #expect(Duration.seconds(seconds).signedShortText == expected)
    }
}
