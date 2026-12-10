import Foundation

extension Duration {
    /// Short format: 6900 s → "1h 55m", 3600 s → "1h", 300 s → "5m", 0 s → "0m".
    /// Leftover seconds are ignored.
    var shortText: String {
        let totalMinutes = max(0, components.seconds) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours == 0 { return "\(minutes)m" }
        if minutes == 0 { return "\(hours)h" }
        return "\(hours)h \(minutes)m"
    }

    /// Like `shortText`, with a sign, for differences: "+2h 10m", "−1h 5m".
    /// Under a minute either way is "+0m".
    var signedShortText: String {
        let magnitude = Duration.seconds(abs(components.seconds))
        let sign = components.seconds <= -60 ? "−" : "+"
        return sign + magnitude.shortText
    }
}
