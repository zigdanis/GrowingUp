import XCTest

@testable import GrowingUp

final class BirthDateTests: XCTestCase {
	private let calendar: Calendar = {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "UTC")!
		return calendar
	}()
	/// The editing started on October 5, 2026 at 12:00.
	private lazy var latest = date(2026, 10, 5, 12, 0)

	private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
		calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
	}

	private func birth(_ date: Date) -> BirthDate {
		BirthDate(date, latest: latest, calendar: calendar)
	}

	func testMidnightMeansTheTimeIsUnknown() {
		XCTAssertFalse(birth(date(2020, 1, 2)).hasTime)
		XCTAssertTrue(birth(date(2020, 1, 2, 6, 30)).hasTime)
		XCTAssertFalse(BirthDate.hasTime(date(2020, 1, 2), calendar: calendar))
		XCTAssertTrue(BirthDate.hasTime(date(2020, 1, 2, 0, 0, 1), calendar: calendar))
	}

	func testAnotherDayKeepsAKnownTimeToTheSecond() {
		var birth = birth(date(2020, 1, 2, 15, 8, 20))
		birth.setDay(date(2021, 3, 4, 9, 45))
		XCTAssertEqual(birth.date, date(2021, 3, 4, 15, 8, 20))
	}

	func testAnotherDayStaysAtMidnightWhileTheTimeIsUnknown() {
		var birth = birth(date(2020, 1, 2))
		birth.setDay(date(2021, 3, 4, 9, 15))
		XCTAssertEqual(birth.date, date(2021, 3, 4))
		XCTAssertFalse(birth.hasTime)
	}

	func testPickingATimeKeepsTheDayDropsTheSecondsAndMakesTheTimeKnown() {
		var birth = birth(date(2020, 1, 2))
		birth.setTime(date(2024, 5, 6, 14, 30, 45))
		XCTAssertEqual(birth.date, date(2020, 1, 2, 14, 30))
		XCTAssertTrue(birth.hasTime)
	}

	func testPickingMidnightStoresMidnightButKeepsTheTimeKnownWhileEditing() {
		var birth = birth(date(2020, 1, 16, 6, 30))
		birth.setTime(date(2020, 1, 1))
		XCTAssertEqual(birth.date, date(2020, 1, 16))
		XCTAssertTrue(birth.hasTime)
	}

	func testTheBirthdayNeverPassesTheStartOfEditing() {
		var unknown = birth(date(2020, 1, 2))
		unknown.setDay(date(2026, 10, 9))
		XCTAssertEqual(unknown.date, date(2026, 10, 5), "An unknown time stops at the start of the day")

		var known = birth(date(2026, 10, 4))
		known.setTime(date(2020, 1, 1, 18, 30))
		XCTAssertEqual(known.date, date(2026, 10, 4, 18, 30))
		known.setDay(date(2026, 10, 9))
		XCTAssertEqual(known.date, latest)
	}
}
