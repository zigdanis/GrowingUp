import Core
import XCTest

@testable import GrowingUp

final class PersonOnDayTests: XCTestCase {
	private let english = Locale(identifier: "en")
	private let calendar: Calendar = {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "UTC")!
		return calendar
	}()

	/// Someone born on June 3, 2020 at 8:00.
	private func shown(_ year: Int, _ month: Int, _ day: Int, photos: [PersonPhoto] = []) -> PersonOnDay {
		var person = Person.createPerson()
		person.name = "Mia"
		person.birthday = calendar.date(from: DateComponents(year: 2020, month: 6, day: 3, hour: 8))!
		person.photos = photos
		return PersonOnDay(person: person, day: CalendarDay(year: year, month: month, day: day), calendar: calendar)
	}

	private func photo(_ precision: PhotoDatePrecision, ageYears: Int? = nil) -> PersonPhoto {
		PersonPhoto(id: UUID(), appPicId: UUID(), precision: precision, ageYears: ageYears, addedAt: Date(timeIntervalSince1970: 0))
	}

	func testBeforeBirthTheSummaryIsTheWait() {
		let before = shown(2019, 3, 1)
		XCTAssertTrue(before.isUnborn)
		XCTAssertEqual(before.summary.localizedCompact(locale: english), "1 year, 3 months")
		XCTAssertEqual(shown(2020, 6, 2).summary.localizedCompact(locale: english), "1 day")
	}

	func testFromTheDayOfBirthTheSummaryIsTheAgeByTheEndOfTheDay() {
		XCTAssertFalse(shown(2020, 6, 3).isUnborn)
		XCTAssertEqual(shown(2020, 6, 3).summary.localizedCompact(locale: english), "0 days")
		XCTAssertEqual(shown(2025, 6, 2).summary.localizedCompact(locale: english), "4 years, 11 months")
		XCTAssertEqual(shown(2025, 6, 3).summary.localizedCompact(locale: english), "5 years", "The whole birthday counts")
	}

	func testTheYearsCompletedCountTheWholeBirthday() {
		XCTAssertEqual(shown(2020, 6, 3).completedYears, 0)
		XCTAssertEqual(shown(2025, 6, 2).completedYears, 4)
		XCTAssertEqual(shown(2025, 6, 3).completedYears, 5)
	}

	func testTheDayOfBirthAndItsAnniversariesAreMilestones() {
		XCTAssertEqual(shown(2020, 6, 3).milestone, .dayOfBirth)
		XCTAssertEqual(shown(2021, 6, 3).milestone, .birthday(years: 1))
		XCTAssertEqual(shown(2025, 6, 3).milestone, .birthday(years: 5))
		XCTAssertNil(shown(2025, 6, 2).milestone)
		XCTAssertNil(shown(2020, 6, 4).milestone)
		XCTAssertNil(shown(2019, 6, 3).milestone, "Before birth")
	}

	func testALeapDayBirthdayIsMarkedOnTheLastDayOfFebruary() {
		var person = Person.createPerson()
		person.birthday = calendar.date(from: DateComponents(year: 2020, month: 2, day: 29, hour: 8))!
		let onDay = { (day: CalendarDay) in PersonOnDay(person: person, day: day, calendar: self.calendar).milestone }
		XCTAssertEqual(onDay(CalendarDay(year: 2021, month: 2, day: 28)), .birthday(years: 1))
		XCTAssertNil(onDay(CalendarDay(year: 2021, month: 3, day: 1)))
		XCTAssertEqual(onDay(CalendarDay(year: 2024, month: 2, day: 29)), .birthday(years: 4))
	}

	func testALaterPhotoIsLabelledUntilTheDayItWasTaken() {
		let adult = photo(.age, ageYears: 18)
		let child = shown(2025, 9, 15, photos: [adult])
		XCTAssertTrue(child.isLater(adult.appPicId))
		XCTAssertEqual(child.laterPhotoLabel(adult.appPicId, locale: english), "18 years")
		let grown = shown(2038, 6, 3, photos: [adult])
		XCTAssertFalse(grown.isLater(adult.appPicId))
		XCTAssertNil(grown.laterPhotoLabel(adult.appPicId, locale: english))
		XCTAssertFalse(child.isLater(nil), "A monogram")
	}

	func testBeforeBirthAnUndatedPhotoIsLaterWithoutALabel() {
		let undated = photo(.none)
		let before = shown(2019, 3, 1, photos: [undated])
		XCTAssertTrue(before.isLater(undated.appPicId))
		XCTAssertNil(before.laterPhotoLabel(undated.appPicId, locale: english))
		XCTAssertNil(MosaicTileText(before, pictureID: undated.appPicId, locale: english).photoText)
	}

	func testTheTileNamesTheAgeAndTheLaterPhoto() {
		let adult = photo(.age, ageYears: 18)
		let child = shown(2025, 9, 15, photos: [adult])
		XCTAssertEqual(
			MosaicTileText(child, pictureID: adult.appPicId, locale: english),
			MosaicTileText(
				ageText: "5 years", photoText: "photo 18 years", accessibilityAge: "5 years, 3 months, Photo from later: 18 years"))
		XCTAssertEqual(
			MosaicTileText(child, pictureID: nil, locale: english), MosaicTileText(ageText: "5 years", accessibilityAge: "5 years, 3 months"))
	}

	func testBeforeBirthTheTileCountsDownAndVoiceOverLeavesThePhotoOut() {
		let adult = photo(.age, ageYears: 18)
		XCTAssertEqual(
			MosaicTileText(shown(2019, 3, 1, photos: [adult]), pictureID: adult.appPicId, locale: english),
			MosaicTileText(ageText: "in 1 year", photoText: "photo 18 years", accessibilityAge: "born in 1 year, 3 months"))
	}
}
