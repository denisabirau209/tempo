import Foundation
@testable import Tempo

/// Calendar with a fixed time zone, so tests give the same result on any Mac.
let testCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
    return calendar
}()

/// A time on the test day (December 1, 2026, unless another day is given).
func time(_ hour: Int, _ minute: Int = 0, day: Int = 1) -> Date {
    testCalendar.date(from: DateComponents(
        year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

@MainActor
enum Apps {
    static let clion = ActiveApp(name: "CLion", bundleID: "com.jetbrains.CLion")
    static let figma = ActiveApp(name: "Figma", bundleID: "com.figma.Desktop")
    static let loginWindow = ActiveApp(name: "loginwindow", bundleID: "com.apple.loginwindow")
    static let notificationCentre = ActiveApp(
        name: "Notification Centre", bundleID: "com.apple.notificationcenterui")
}
