import Core
import XCTest

@testable import GrowingUp

/// Where days lie along the time ruler's two scales, and which day each scale points at.
final class TimeRulerScaleTests: XCTestCase {
	private let scale = TimeRulerScale(
		range: CalendarDay(year: 2020, month: 6, day: 3)...CalendarDay(year: 2029, month: 11, day: 28))

	func testDayArithmeticMatchesTheCalendar() {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(secondsFromGMT: 0)!
		var day = CalendarDay(year: 1899, month: 12, day: 25)
		for _ in 0..<2_000 {
			XCTAssertEqual(TimeRulerScale.day(julianDay: TimeRulerScale.julianDay(of: day)), day)
			let next = day.adding(days: 47, calendar: calendar)
			XCTAssertEqual(TimeRulerScale.julianDay(of: next) - TimeRulerScale.julianDay(of: day), 47, "\(day.isoString)")
			day = next
		}
		XCTAssertEqual(TimeRulerScale.numberOfDays(year: 2024, month: 2), 29)
		XCTAssertEqual(TimeRulerScale.numberOfDays(year: 2100, month: 2), 28)
	}

	func testTheDayScalePointsAtTheNearestTick() {
		XCTAssertEqual(scale.dayCount, CalendarDay(year: 2020, month: 6, day: 3).days(to: CalendarDay(year: 2029, month: 11, day: 28)) + 1)
		let day = CalendarDay(year: 2021, month: 11, day: 5)
		let offset = scale.dayOffset(of: day)
		XCTAssertEqual(scale.day(atDayOffset: offset + 7), day)
		XCTAssertEqual(scale.day(atDayOffset: offset + 8), CalendarDay(year: 2021, month: 11, day: 6))
		XCTAssertEqual(scale.settledDayOffset(offset - 6), offset)
		XCTAssertEqual(scale.day(atDayOffset: -500), scale.range.lowerBound)
		XCTAssertEqual(scale.day(atDayOffset: 1_000_000_000), scale.range.upperBound)
	}

	func testTheMonthScaleKeepsTheDayOfTheMonth() {
		let january = CalendarDay(year: 2024, month: 1, day: 31)
		let offset = scale.monthOffset(of: january)
		XCTAssertEqual(scale.day(atMonthOffset: offset + TimeRulerScale.monthWidth, preservingDay: 31), CalendarDay(year: 2024, month: 2, day: 29))
		XCTAssertEqual(scale.day(atMonthOffset: offset + 2 * TimeRulerScale.monthWidth, preservingDay: 31), CalendarDay(year: 2024, month: 3, day: 31))
		let settled = scale.settledMonthOffset(offset + 3, preservingDay: 31)
		XCTAssertEqual(scale.day(atMonthOffset: settled, preservingDay: 31), CalendarDay(year: 2024, month: 2, day: 29))
		XCTAssertEqual(scale.day(atMonthOffset: 0, preservingDay: 1), scale.range.lowerBound, "The first month starts at the day of birth")
		XCTAssertEqual(scale.monthCount, 9 * 12 + 6)
	}

	func testBothEndsOfAPartialFirstAndLastMonthAreReachable() {
		// The range starts on June 3 and ends on November 28; a drag that keeps the 28th or the 1st must still land on them.
		XCTAssertEqual(scale.day(atMonthOffset: 0, preservingDay: 28), CalendarDay(year: 2020, month: 6, day: 3), "Not June 28")
		XCTAssertEqual(scale.day(atMonthOffset: -40, preservingDay: 28), scale.range.lowerBound, "The rubber band past the start")
		XCTAssertEqual(scale.day(atMonthOffset: scale.monthLength, preservingDay: 1), CalendarDay(year: 2029, month: 11, day: 28), "Not November 1")
		XCTAssertEqual(scale.day(atMonthOffset: scale.monthLength + 40, preservingDay: 1), scale.range.upperBound)
		XCTAssertEqual(scale.settledMonthOffset(0, preservingDay: 28), scale.monthOffset(of: scale.range.lowerBound))
		XCTAssertEqual(scale.settledMonthOffset(scale.monthLength, preservingDay: 1), scale.monthOffset(of: scale.range.upperBound))
		// Inside the first and last months, the kept day of the month still counts.
		let firstMonthEnd = scale.monthStart(at: 1) - 1
		XCTAssertEqual(scale.day(atMonthOffset: firstMonthEnd, preservingDay: 28), CalendarDay(year: 2020, month: 6, day: 28))
		XCTAssertEqual(scale.day(atMonthOffset: scale.monthStart(at: scale.monthCount - 1) + 0.5, preservingDay: 1), CalendarDay(year: 2029, month: 11, day: 1))
		XCTAssertEqual(scale.day(atDayOffset: 0), scale.range.lowerBound)
		XCTAssertEqual(scale.day(atDayOffset: scale.dayLength), scale.range.upperBound)
	}

	func testARangeOfOneDayPointsAtThatDayEverywhere() {
		let day = CalendarDay(year: 2026, month: 11, day: 28)
		let single = TimeRulerScale(range: day...day)
		XCTAssertEqual(single.dayCount, 1)
		XCTAssertEqual(single.dayLength, 0)
		XCTAssertEqual(single.monthCount, 1)
		for offset: CGFloat in [-100, 0, 3, 5, 10, 100] {
			XCTAssertEqual(single.day(atDayOffset: offset), day)
			XCTAssertEqual(single.day(atMonthOffset: offset, preservingDay: 1), day)
			XCTAssertEqual(single.day(atMonthOffset: offset, preservingDay: 31), day)
		}
		XCTAssertEqual(single.settledDayOffset(40), 0)
		XCTAssertEqual(single.settledMonthOffset(0, preservingDay: 1), single.monthOffset(of: day))
	}
}
