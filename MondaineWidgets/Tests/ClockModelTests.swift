import XCTest
@testable import MondaineWidgets

final class ClockModelTests: XCTestCase {
    func testAnglesAtThreeThirty() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-20T03:30:00Z"))
        let angles = ClockAngles(date: date, timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: 0)))
        XCTAssertEqual(angles.hour, 105, accuracy: 0.001)
        XCTAssertEqual(angles.minute, 180, accuracy: 0.001)
        XCTAssertEqual(angles.second, 0)
    }
    func testZoneConversion() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-20T03:30:00Z"))
        let angles = ClockAngles(date: date, timeZone: try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai")))
        XCTAssertEqual(angles.hour, 345, accuracy: 0.001)
    }
    func testScheduleCrossesDSTWithAbsoluteMinutes() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-01T05:59:30Z"))
        let dates = ClockSchedule.dates(from: date)
        XCTAssertEqual(dates.count, 121)
        XCTAssertEqual(dates[0], date)
        XCTAssertEqual(dates[1].timeIntervalSince(date), 30)
        XCTAssertTrue(zip(dates, dates.dropFirst()).allSatisfy { $1 > $0 })
        XCTAssertEqual(dates[2].timeIntervalSince(dates[1]), 60)
    }
    func testInvalidCityFallsBackToLocal() {
        XCTAssertEqual(ClockCity.find("invalid"), .local)
        XCTAssertNotNil(TimeZone(identifier: "Europe/Zurich"))
    }
    func testStop2GoSweepMatchesEveryMinuteOfTheDay() throws {
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        for minute in stride(from: 0, to: 1440, by: 7) {
            let start = Date(timeIntervalSince1970: Double(minute) * 60)
            for (slot, m) in Stop2Go.slots(at: start, timeZone: zone) {
                XCTAssertEqual(m % 5, slot)
                XCTAssertLessThan((m - minute + 1440) % 1440, 5)
                let phase = Stop2Go.phase(minute: m)
                for second in [0, 20, 58.4] {
                    let sinceMidnight = (Double(m) * 60 + second).truncatingRemainder(dividingBy: 86_400)
                    let angle = sinceMidnight.truncatingRemainder(dividingBy: 58.5) / 58.5 * 360 - phase
                    XCTAssertEqual(cos((angle - second / 58.5 * 360) * .pi / 180), 1, accuracy: 1e-9)
                }
            }
        }
    }
    func testSweepPhaseFollowsTheDay() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York")), iso = ISO8601DateFormatter()
        // 23:58 local on 2026-12-31, so the later slots fall on the next day.
        let now = try XCTUnwrap(iso.date(from: "2027-01-01T04:58:00Z"))
        let midnight = 9495.0 * 86_400
        for (_, minute) in Stop2Go.slots(at: now, timeZone: zone) {
            let day = Stop2Go.day(minute: minute, at: now, timeZone: zone)
            XCTAssertEqual(day, minute >= 1438 ? 9495 : 9496)
            let start = midnight + Double(day - 9495) * 86_400 + Double(minute) * 60
            let angle = start.truncatingRemainder(dividingBy: 58.5) / 58.5 * 360 - Stop2Go.phase(minute: minute, day: day)
            XCTAssertEqual(cos(angle * .pi / 180), 1, accuracy: 1e-9)
        }
        // Seen on the desktop on 2026-12-31 before the day was included.
        XCTAssertEqual(Stop2Go.phase(minute: 0, day: 9495), 221.5, accuracy: 0.1)
    }
    func testMinuteSlotsCoverTheNextSixMinutesAcrossMidnight() throws {
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let slots = Stop2Go.slots(at: Date(timeIntervalSince1970: 1438 * 60), timeZone: zone, count: Stop2Go.minuteSlotCount)
        XCTAssertEqual(Set(slots.map(\.minute)), [1438, 1439, 0, 1, 2, 3])
        XCTAssertTrue(slots.allSatisfy { $0.minute % 6 == $0.slot })
    }
    func testMinuteGlideJoinsTheRestingHandsAllDay() {
        func distance(_ a: Double, _ b: Double) -> Double { abs((a - b).remainder(dividingBy: 360)) }
        // 0.5 is the Mac lead, 0 the iPhone one.
        for lead in [0, 0.5] { for minute in 0..<1440 {
            func angle(_ second: Double) -> Double {
                second / Stop2Go.minuteGlidePeriod * 360 - Stop2Go.minuteGlideOffset(lead: lead)
            }
            let start = Double(minute) * 60 - lead
            XCTAssertLessThan(distance(angle(start), Double(minute - 1) * 6), 1e-6)
            XCTAssertLessThan(distance(angle(start + Stop2Go.minuteGlide), Double(minute) * 6), 0.05)
        } }
    }
    func testStop2GoIsOffWhenTheDayIsNot24Hours() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York")), iso = ISO8601DateFormatter()
        XCTAssertFalse(Stop2Go.isAvailable(on: try XCTUnwrap(iso.date(from: "2026-11-01T18:00:00Z")), timeZone: zone))
        XCTAssertTrue(Stop2Go.isAvailable(on: try XCTUnwrap(iso.date(from: "2026-11-02T18:00:00Z")), timeZone: zone))
    }
    func testThreeMinuteScheduleStaysInsideTheSlotWindow() {
        let dates = ClockSchedule.dates(from: Date(timeIntervalSince1970: 59), every: 3)
        XCTAssertEqual(dates.count, 41)
        XCTAssertTrue(zip(dates, dates.dropFirst()).allSatisfy { $1.timeIntervalSince($0) <= 180 })
    }
}
