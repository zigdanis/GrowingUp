import Core
import XCTest

@testable import GrowingUp

final class PhotoDateRangeTests: XCTestCase {
	private let calendar: Calendar = {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "UTC")!
		return calendar
	}()

	private func range(born birth: CalendarDay, today: CalendarDay) -> PhotoDateRange {
		let birthday = calendar.date(byAdding: .hour, value: 10, to: birth.startOfDay(in: calendar))!
		return PhotoDateRange(birthday: birthday, today: today, calendar: calendar)
	}

	private func draft(
		_ precision: PhotoDatePrecision, takenDay: CalendarDay? = nil, ageYears: Int? = nil, exifDay: CalendarDay? = nil
	) -> PersonPhotoDraft {
		PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(id: UUID(), uiImage: nil), precision: precision, takenDay: takenDay, ageYears: ageYears,
			exifDay: exifDay, addedAt: Date(timeIntervalSince1970: 0))
	}

	func testTheRangeReachesTenMonthsBeforeBirthAndStopsAtTheCurrentAge() {
		let dates = range(born: CalendarDay(year: 2018, month: 3, day: 15), today: CalendarDay(year: 2026, month: 12, day: 14))
		XCTAssertEqual(dates.earliestDay, CalendarDay(year: 2017, month: 5, day: 15))
		XCTAssertEqual(dates.years, 2017...2026)
		XCTAssertEqual(dates.ages, 0...8)
		XCTAssertEqual(dates.clampedYear(2010), 2017)
		XCTAssertEqual(dates.clampedYear(2030), 2026)
		XCTAssertEqual(dates.clampedAge(-1), 0)
		XCTAssertEqual(dates.clampedAge(12), 8)
	}

	func testANewbornsOnlyAgeIsUnderAYear() {
		let today = CalendarDay(year: 2026, month: 12, day: 14)
		XCTAssertEqual(range(born: today, today: today).ages, 0...0)
	}

	func testTheMonthGridOffersTheMonthsBetweenTheEarliestDayAndToday() {
		let dates = range(born: CalendarDay(year: 2018, month: 3, day: 15), today: CalendarDay(year: 2026, month: 12, day: 14))
		XCTAssertFalse(dates.allowsMonth(4, of: 2017))
		XCTAssertTrue(dates.allowsMonth(5, of: 2017), "The earliest day falls mid-month")
		XCTAssertTrue(dates.allowsMonth(12, of: 2026))
		XCTAssertFalse(dates.allowsMonth(1, of: 2027))
	}

	func testTheDayPickerShowsTheDraftsDayElseItsRecordedDayWithinTheRange() {
		let today = CalendarDay(year: 2026, month: 12, day: 14)
		let dates = range(born: CalendarDay(year: 2018, month: 3, day: 15), today: today)
		let recorded = CalendarDay(year: 2020, month: 7, day: 1)
		let chosen = CalendarDay(year: 2021, month: 6, day: 2)
		XCTAssertEqual(dates.shownDay(of: draft(.day, takenDay: chosen, exifDay: recorded)), chosen)
		XCTAssertEqual(dates.shownDay(of: draft(.month, takenDay: chosen, exifDay: recorded)), recorded)
		XCTAssertEqual(dates.shownDay(of: draft(.none)), today)
		XCTAssertEqual(dates.shownDay(of: draft(.none, exifDay: CalendarDay(year: 2001, month: 1, day: 1))), dates.earliestDay)
		XCTAssertEqual(dates.shownDay(of: draft(.none, exifDay: CalendarDay(year: 2030, month: 1, day: 1))), today)
	}

	func testTheAgeWheelStartsAtTheAgeOnTheDraftsDay() {
		let dates = range(born: CalendarDay(year: 2018, month: 3, day: 15), today: CalendarDay(year: 2026, month: 12, day: 14))
		XCTAssertEqual(dates.startingAge(of: draft(.age, ageYears: 5)), 5)
		XCTAssertEqual(dates.startingAge(of: draft(.age, ageYears: 40)), 8)
		XCTAssertEqual(dates.startingAge(of: draft(.day, takenDay: CalendarDay(year: 2021, month: 3, day: 15))), 3, "A birthday counts")
		XCTAssertEqual(dates.startingAge(of: draft(.day, takenDay: CalendarDay(year: 2021, month: 3, day: 14))), 2)
		XCTAssertEqual(dates.startingAge(of: draft(.day, takenDay: CalendarDay(year: 2017, month: 9, day: 1))), 0, "Before birth")
		XCTAssertEqual(dates.startingAge(of: draft(.none)), 0)
	}
}
