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
    static func dates(from now: Date, minutes: Int = 120, every step: Int = 1) -> [Date] {
        let boundary = floor(now.timeIntervalSince1970 / 60) * 60
        return [now] + stride(from: step, through: max(step, minutes), by: step)
            .map { Date(timeIntervalSince1970: boundary + Double($0) * 60) }
    }
}

/// Timing of the Swiss railway second hand: 58.5 s sweep, then a 1.5 s hold at twelve.
enum Stop2Go {
    static let sweep = 58.5
    /// Minutes of motion carried by one timeline entry. The slot wheel must divide a day evenly.
    static let slotCount = 5
    /// Same for the stepping minute hand; even, because odd and even minutes take turns being visible.
    static let minuteSlotCount = 6

    /// How long the minute hand takes to glide to the next mark, as in the main app.
    static let minuteGlide = 0.25
    /// How long before the full minute the glide starts. On the Mac the minute hand moves alone while the second
    /// hand still waits at twelve: glide 59.5-59.75 s, both hands at rest for 0.25 s, second hand leaves at 60 s.
    /// The iPhone widget keeps gliding on the minute.
    #if os(macOS)
    static let minuteLead = 0.5
    #else
    static let minuteLead = 0.0
    #endif
    /// Period of a hand that covers one mark in `minuteGlide` and also gains exactly one mark per minute on whole
    /// turns, so a single hand starts every glide on the mark it leaves (after subtracting `minuteGlideOffset(lead:)`).
    static let minuteGlidePeriod = 360 / ((6 / minuteGlide * 60 / 360).rounded() * 6 + 0.1)
    static func minuteGlideOffset(lead: Double = minuteLead) -> Double { 6 - lead / minuteGlidePeriod * 360 }

    /// A sweep hand turns by (local seconds since a fixed date / 58.5). `phase` is the angle to subtract so the
    /// hand of `minute` starts at twelve. 58.5 s does not divide a day, so the day matters: it adds 332.3° each
    /// day and repeats every 13 days. `day` is counted from 2001-01-01; see `phaseDay`.
    static func phase(minute: Int, day: Int = 0) -> Double {
        (Double(day % 13) * 86_400 + Double(minute) * 60).truncatingRemainder(dividingBy: sweep) / sweep * 360
    }

    /// Local day of a slot's minute; minutes before the current one belong to tomorrow.
    /// Measured on the macOS 27.4 desktop. The iPhone widget keeps the old midnight-based phase (day 0).
    static func phaseDay(minute: Int, at date: Date, timeZone: TimeZone) -> Int {
        #if os(macOS)
        return day(minute: minute, at: date, timeZone: timeZone)
        #else
        return 0
        #endif
    }

    static func day(minute: Int, at date: Date, timeZone: TimeZone) -> Int {
        let local = Int(floor(date.timeIntervalSinceReferenceDate)) + timeZone.secondsFromGMT(for: date)
        let today = Int(floor(Double(local) / 86_400))
        return minute < (local - today * 86_400) / 60 ? today + 1 : today
    }

    /// Minute of the local day shown by each slot (minute % count): the current minute and the ones after it.
    /// Between two entries only the slots of finished minutes change, and those are hidden.
    static func slots(at date: Date, timeZone: TimeZone, count: Int = slotCount) -> [(slot: Int, minute: Int)] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let now = Int(date.timeIntervalSince(calendar.startOfDay(for: date)) / 60)
        return (0..<count).map { ($0, (now + ($0 - now % count + count) % count) % 1440) }
    }

    /// False on days that are not 24 h long: the system hand's phase after a DST change is unverified.
    static func isAvailable(on date: Date, timeZone: TimeZone) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.dateInterval(of: .day, for: date)?.duration == 86_400
    }
}
