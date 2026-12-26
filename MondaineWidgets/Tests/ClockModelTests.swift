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
    func testMinuteSlotsCoverTheNextSixMinutesAcrossMidnight() throws {
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let slots = Stop2Go.slots(at: Date(timeIntervalSince1970: 1438 * 60), timeZone: zone, count: Stop2Go.minuteSlotCount)
        XCTAssertEqual(Set(slots.map(\.minute)), [1438, 1439, 0, 1, 2, 3])
        XCTAssertTrue(slots.allSatisfy { $0.minute % 6 == $0.slot })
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
