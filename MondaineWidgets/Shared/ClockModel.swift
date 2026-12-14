import Foundation

/// Empty identifier follows the device time zone, including travel and DST changes.
struct ClockCity: Identifiable, Hashable {
    let id: String
    let name: String
    var timeZone: TimeZone { TimeZone(identifier: id) ?? .autoupdatingCurrent }
    static let local = ClockCity(id: "", name: "当地时间")
    static let all: [ClockCity] = [local] + TimeZone.knownTimeZoneIdentifiers.map {
        ClockCity(id: $0, name: $0.split(separator: "/").last.map(String.init)?.replacingOccurrences(of: "_", with: " ") ?? $0)
    }
    static func find(_ id: String) -> ClockCity { all.first { $0.id == id } ?? local }
}

struct ClockAngles {
    let hour: Double
    let minute: Double
    let second: Double
    init(date: Date, timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        let seconds = Double(parts.second ?? 0)
        let minutes = Double(parts.minute ?? 0) + seconds / 60
        hour = (Double((parts.hour ?? 0) % 12) + minutes / 60) * 30
        minute = minutes * 6
        second = seconds * 6
    }
}

enum ClockSchedule {
    /// Absolute dates avoid DST gaps/repeated hours. First entry always reflects now.
    static func dates(from now: Date, minutes: Int = 120) -> [Date] {
        let boundary = floor(now.timeIntervalSince1970 / 60) * 60
        return [now] + (1...max(1, minutes)).map { Date(timeIntervalSince1970: boundary + Double($0) * 60) }
    }
}
