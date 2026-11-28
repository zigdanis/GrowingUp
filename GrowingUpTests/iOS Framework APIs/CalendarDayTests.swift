import XCTest

@testable import Core

final class CalendarDayTests: XCTestCase {
	private let moscow = CalendarDayTests.calendar("Europe/Moscow")
	private let honolulu = CalendarDayTests.calendar("Pacific/Honolulu")

	private static func calendar(_ identifier: String) -> Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
		return calendar
	}

	func testTheISOStringReadsOnlyRealDays() throws {
		XCTAssertEqual(CalendarDay(isoString: "2024-02-29"), CalendarDay(year: 2024, month: 2, day: 29))
		XCTAssertEqual(try XCTUnwrap(CalendarDay(isoString: "0987-01-05")).isoString, "0987-01-05")
		let invalid = [
			"2023-02-29", "2024-02-30", "2024-13-01", "2024-00-10", "2024-04-31", "2024-01-00", "2024-1-05", "24-01-05",
			"2024/01/05", "2024-01-05T00:00", " 2024-01-05", "2024-٠١-05", "", "abcd-ef-gh"
		]
		for text in invalid {
			XCTAssertNil(CalendarDay(isoString: text), text)
		}
		XCTAssertEqual(CalendarDay(year: 2026, month: 11, day: 8).isoString, "2026-11-08")
	}

	func testCodableUsesTheISOStringAndRejectsAnythingElse() throws {
		let day = CalendarDay(year: 2026, month: 3, day: 9)
		XCTAssertEqual(String(bytes: try JSONEncoder().encode([day]), encoding: .utf8), #"["2026-03-09"]"#)
		XCTAssertEqual(try JSONDecoder().decode([CalendarDay].self, from: Data(#"["2026-03-09"]"#.utf8)), [day])
		XCTAssertThrowsError(try JSONDecoder().decode([CalendarDay].self, from: Data(#"["2026-02-30"]"#.utf8)))
	}

	func testTheSameInstantFallsOnTheDayOfEachTimeZone() {
		// 2026-01-01 05:00 UTC: already New Year in Moscow, still New Year's Eve in Honolulu.
		let instant = Date(timeIntervalSince1970: 1_767_243_600)
		XCTAssertEqual(CalendarDay(date: instant, calendar: moscow), CalendarDay(year: 2026, month: 1, day: 1))
		XCTAssertEqual(CalendarDay(date: instant, calendar: honolulu), CalendarDay(year: 2025, month: 12, day: 31))
		XCTAssertEqual(CalendarDay.today(now: instant, calendar: honolulu), CalendarDay(year: 2025, month: 12, day: 31))
	}

	func testANonGregorianCalendarOnlyLendsItsTimeZone() {
		var buddhist = Calendar(identifier: .buddhist)
		buddhist.timeZone = moscow.timeZone
		let instant = Date(timeIntervalSince1970: 1_767_243_600)
		XCTAssertEqual(CalendarDay(date: instant, calendar: buddhist), CalendarDay(year: 2026, month: 1, day: 1))
	}

	func testTheDayStartsAndEndsInTheTimeZoneOfTheCalendar() {
		let day = CalendarDay(year: 2026, month: 6, day: 15)
		let start = day.startOfDay(in: moscow)
		XCTAssertEqual(start, Date(timeIntervalSince1970: 1_781_470_800), "Midnight in Moscow is 21:00 UTC the day before")
		XCTAssertEqual(day.endOfDay(in: moscow).timeIntervalSince(start), 86_399)
		XCTAssertEqual(CalendarDay(date: day.endOfDay(in: moscow), calendar: moscow), day)
	}

	func testTheEndOfTheDayCountsABirthdayWhoseHourComesLate() throws {
		let birthday = try XCTUnwrap(moscow.date(from: DateComponents(year: 2020, month: 5, day: 10, hour: 23, minute: 30)))
		let anniversary = CalendarDay(year: 2026, month: 5, day: 10)
		let summary = AgeSummary(birthday: birthday, now: anniversary.endOfDay(in: moscow), finestUnit: .days, calendar: moscow)
		XCTAssertEqual(summary.primary, AgeUnitValue(value: 6, unit: .years))
	}

	func testADaylightSavingChangeKeepsTheDayWhole() {
		var newYork = Calendar(identifier: .gregorian)
		newYork.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
		let springForward = CalendarDay(year: 2026, month: 3, day: 8)
		XCTAssertEqual(springForward.endOfDay(in: newYork).timeIntervalSince(springForward.startOfDay(in: newYork)), 82_799)
		XCTAssertEqual(springForward.adding(days: 1, calendar: newYork), CalendarDay(year: 2026, month: 3, day: 9))
		XCTAssertEqual(springForward.days(to: CalendarDay(year: 2026, month: 3, day: 9), calendar: newYork), 1)
	}

	func testAddingDaysCrossesMonthsYearsAndLeapDays() {
		let leapDay = CalendarDay(year: 2024, month: 2, day: 29)
		XCTAssertEqual(leapDay.adding(days: 1), CalendarDay(year: 2024, month: 3, day: 1))
		XCTAssertEqual(leapDay.adding(days: -60), CalendarDay(year: 2023, month: 12, day: 31))
		XCTAssertEqual(leapDay.adding(days: 366), CalendarDay(year: 2025, month: 3, day: 1))
		XCTAssertEqual(CalendarDay(year: 2023, month: 12, day: 31).days(to: leapDay), 60)
		XCTAssertEqual(leapDay.days(to: CalendarDay(year: 2023, month: 12, day: 31)), -60)
		XCTAssertEqual(leapDay.days(to: leapDay), 0)
	}

	func testAddingMonthsKeepsTheDayOrTheLastDayOfAShorterMonth() {
		let lastOfJanuary = CalendarDay(year: 2023, month: 1, day: 31)
		let february = lastOfJanuary.adding(months: 1)
		XCTAssertEqual(february, CalendarDay(year: 2023, month: 2, day: 28))
		XCTAssertEqual(february.adding(months: 1), CalendarDay(year: 2023, month: 3, day: 28), "Without a target, the day it has")
		XCTAssertEqual(february.adding(months: 1, preservingDay: 31), CalendarDay(year: 2023, month: 3, day: 31))
		XCTAssertEqual(CalendarDay(year: 2024, month: 1, day: 31).adding(months: 1), CalendarDay(year: 2024, month: 2, day: 29))
		XCTAssertEqual(lastOfJanuary.adding(months: 3), CalendarDay(year: 2023, month: 4, day: 30))
		XCTAssertEqual(lastOfJanuary.adding(months: -2), CalendarDay(year: 2022, month: 11, day: 30))
		XCTAssertEqual(lastOfJanuary.adding(months: 12), CalendarDay(year: 2024, month: 1, day: 31))
		XCTAssertEqual(CalendarDay(year: 2024, month: 2, day: 29).adding(months: 12), CalendarDay(year: 2025, month: 2, day: 28))
		XCTAssertEqual(CalendarDay(year: 2024, month: 2, day: 29).adding(months: 48), CalendarDay(year: 2028, month: 2, day: 29))
	}

	func testDaysOrderByYearThenMonthThenDay() {
		let days = [
			CalendarDay(year: 2025, month: 1, day: 2), CalendarDay(year: 2024, month: 12, day: 31), CalendarDay(year: 2025, month: 1, day: 1)
		]
		XCTAssertEqual(days.sorted().map(\.isoString), ["2024-12-31", "2025-01-01", "2025-01-02"])
		XCTAssertTrue(CalendarDay(year: 2025, month: 2, day: 1) > CalendarDay(year: 2025, month: 1, day: 31))
	}
}
