import Core
import XCTest

@testable import GrowingUp

final class TimeRulerScaleTests: XCTestCase {
	private let scale = TimeRulerScale(
		range: CalendarDay(year: 2020, month: 6, day: 3)...CalendarDay(year: 2029, month: 11, day: 28))

	func testTheDayScalePointsAtTheNearestTick() {
		XCTAssertEqual(scale.dayCount, 3466, "June 3, 2020 through November 28, 2029")
		let day = CalendarDay(year: 2021, month: 11, day: 5)
		let offset = scale.dayOffset(of: day)
		XCTAssertEqual(scale.day(atDayOffset: offset + 7), day)
		XCTAssertEqual(scale.day(atDayOffset: offset + 8), CalendarDay(year: 2021, month: 11, day: 6))
		XCTAssertEqual(scale.settledDayOffset(offset - 6), offset)
		XCTAssertEqual(scale.day(atDayOffset: -500), scale.range.lowerBound)
		XCTAssertEqual(scale.day(atDayOffset: 1_000_000_000), scale.range.upperBound)
	}

	func testBothEndsOfTheRangeAreReachable() {
		XCTAssertEqual(scale.day(atDayOffset: 0), scale.range.lowerBound)
		XCTAssertEqual(scale.day(atDayOffset: scale.dayLength), scale.range.upperBound)
	}

	func testARangeOfOneDayPointsAtThatDayEverywhere() {
		let day = CalendarDay(year: 2026, month: 11, day: 28)
		let single = TimeRulerScale(range: day...day)
		XCTAssertEqual(single.dayCount, 1)
		XCTAssertEqual(single.dayLength, 0)
		for offset: CGFloat in [-100, 0, 3, 5, 10, 100] {
			XCTAssertEqual(single.day(atDayOffset: offset), day)
		}
		XCTAssertEqual(single.settledDayOffset(40), 0)
	}
}
