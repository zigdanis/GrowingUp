import XCTest

@testable import Core

final class PhotoDateTests: XCTestCase {
	private let birthday = CalendarDay(year: 2018, month: 3, day: 15)

	func testEachPrecisionKeepsOnlyItsOwnValue() {
		let day = CalendarDay(year: 2021, month: 6, day: 20)
		XCTAssertEqual(PhotoDate.day(day), PhotoDate(precision: .day, takenDay: day, ageYears: nil))
		XCTAssertEqual(
			PhotoDate.month(6, of: 2021), PhotoDate(precision: .month, takenDay: CalendarDay(year: 2021, month: 6, day: 1), ageYears: nil))
		XCTAssertEqual(PhotoDate.year(2021), PhotoDate(precision: .year, takenDay: CalendarDay(year: 2021, month: 1, day: 1), ageYears: nil))
		XCTAssertEqual(PhotoDate.age(3), PhotoDate(precision: .age, takenDay: nil, ageYears: 3))
		XCTAssertEqual(PhotoDate.undated, PhotoDate(precision: .none, takenDay: nil, ageYears: nil))
	}

	func testAPeriodMatchesOnlyAtItsOwnPrecision() {
		let first = CalendarDay(year: 2021, month: 1, day: 1)
		XCTAssertTrue(PhotoDate.day(first).isDay(first))
		XCTAssertFalse(PhotoDate.day(first).isMonth(1, of: 2021))
		XCTAssertFalse(PhotoDate.month(1, of: 2021).isDay(first))
		XCTAssertTrue(PhotoDate.month(1, of: 2021).isMonth(1, of: 2021))
		XCTAssertFalse(PhotoDate.month(1, of: 2021).isMonth(1, of: 2022))
		XCTAssertFalse(PhotoDate.month(1, of: 2021).isMonth(2, of: 2021))
		XCTAssertFalse(PhotoDate.month(1, of: 2021).isYear(2021))
		XCTAssertTrue(PhotoDate.year(2021).isYear(2021))
		XCTAssertFalse(PhotoDate.year(2021).isMonth(1, of: 2021))
	}

	func testStoredDatesMatchByTheirPeriodWhateverElseTheyHold() {
		let day = CalendarDay(year: 2021, month: 6, day: 20)
		XCTAssertTrue(PhotoDate(precision: .day, takenDay: day, ageYears: 3).isDay(day))
		XCTAssertTrue(PhotoDate(precision: .month, takenDay: day).isMonth(6, of: 2021))
		XCTAssertTrue(PhotoDate(precision: .year, takenDay: day).isYear(2021))
	}

	func testAPrecisionWithoutItsValueIsDatedButHasNoDay() {
		for precision in [PhotoDatePrecision.day, .month, .year, .age] {
			let date = PhotoDate(precision: precision)
			XCTAssertTrue(date.isDated)
			XCTAssertNil(date.anchorDay(birthday: birthday))
		}
		XCTAssertFalse(PhotoDate.undated.isDated)
	}

	func testADraftTakesAWholeDate() {
		var draft = PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(id: UUID(), uiImage: nil), precision: .day, takenDay: CalendarDay(year: 2021, month: 6, day: 20),
			addedAt: Date(timeIntervalSince1970: 0))
		draft.date = .age(3)
		XCTAssertEqual(draft.precision, .age)
		XCTAssertNil(draft.takenDay, "The day it had before is gone")
		XCTAssertEqual(draft.ageYears, 3)
		XCTAssertEqual(draft.photo.date, .age(3))
	}
}
