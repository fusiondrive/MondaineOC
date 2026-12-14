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
}
