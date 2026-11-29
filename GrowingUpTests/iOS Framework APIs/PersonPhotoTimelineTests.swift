import XCTest

@testable import Core

/// Which photo stands for a person today, and which shows them on any other day.
final class PersonPhotoTimelineTests: XCTestCase {
	private let calendar: Calendar = {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		return calendar
	}()
	private let birthday = CalendarDay(year: 2020, month: 3, day: 15)

	private func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay {
		CalendarDay(year: year, month: month, day: day)
	}

	/// A photo added at noon on `added`, or at `addedAt` seconds into 2026.
	private func photo(
		_ precision: PhotoDatePrecision, on takenDay: CalendarDay? = nil, age: Int? = nil, added: CalendarDay? = nil,
		addedAt: TimeInterval = 0, id: UUID = UUID()
	) -> PersonPhoto {
		let addedDate = (added ?? day(2026, 1, 1)).startOfDay(in: calendar).addingTimeInterval(12 * 3600 + addedAt)
		return PersonPhoto(
			id: id, appPicId: UUID(), precision: precision, takenDay: takenDay, ageYears: age,
			source: precision == .none ? .unspecified : .manual, addedAt: addedDate)
	}

	/// Born at 21:00 on `birthday`, late in the day, which still counts as the day of birth.
	private func person(_ photos: [PersonPhoto], born: CalendarDay? = nil, appPicId: UUID? = nil) -> Person {
		Person(
			id: UUID(), name: "Mia", birthday: (born ?? birthday).startOfDay(in: calendar).addingTimeInterval(21 * 3600), appPicId: appPicId,
			widgetPicId: nil, isOnWidget: false, createdDate: .distantPast, photos: photos)
	}

	private func primary(_ photos: [PersonPhoto], born: CalendarDay? = nil) -> PersonPhoto? {
		PersonPhoto.primary(of: photos, birthday: born ?? birthday, calendar: calendar)
	}

	private func id(_ last: Int) -> UUID {
		UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", last)) ?? UUID()
	}

	// MARK: - Primary photo

	/// An undated photo ranks by the day it was added, so one added before a photo dated later never replaces it, and one
	/// added after it does.
	func testThePrimaryPhotoIsTheLatestByEffectiveDayThenByWhenItWasAdded() {
		let baby = photo(.day, on: day(2021, 1, 1), added: day(2026, 6, 1))
		let screenshot = photo(.none, added: day(2025, 5, 1))
		XCTAssertEqual(primary([baby, screenshot]), screenshot, "Added in 2025, it ranks after a photo taken in 2021")
		let recent = photo(.month, on: day(2025, 9, 20), added: day(2026, 6, 2))
		XCTAssertEqual(primary([baby, screenshot, recent]), recent)
		let latest = photo(.none, added: day(2026, 6, 3))
		XCTAssertEqual(primary([baby, screenshot, recent, latest]), latest)
		XCTAssertEqual(
			PersonPhoto.timeline(of: [latest, recent, baby, screenshot], birthday: birthday, calendar: calendar),
			[baby, screenshot, recent, latest])
		XCTAssertNil(primary([]))
	}

	func testPhotosOfOneDayOrderByWhenTheyWereAddedThenByIdentity() {
		let earlier = photo(.day, on: day(2024, 6, 1), addedAt: 1, id: id(9))
		let later = photo(.day, on: day(2024, 6, 1), addedAt: 2, id: id(1))
		let twin = photo(.day, on: day(2024, 6, 1), addedAt: 2, id: id(2))
		XCTAssertEqual(PersonPhoto.timeline(of: [twin, later, earlier], birthday: birthday, calendar: calendar), [earlier, later, twin])
		XCTAssertEqual(primary([later, earlier]), later)
	}

	func testTheStoredMainPictureNamesThePhotoOfToday() {
		let older = photo(.day, on: day(2021, 1, 1))
		let newer = photo(.day, on: day(2024, 1, 1))
		XCTAssertEqual(person([older, newer], appPicId: older.appPicId).photo(on: nil, calendar: calendar), older)
		XCTAssertNil(person([older, newer]).photo(on: nil, calendar: calendar))
	}

	// MARK: - Anchor days

	func testApproximateDatesStartAtTheirPeriodOrOnTheBirthdayWithinIt() {
		let anchor = { (photo: PersonPhoto) in photo.anchorDay(birthday: self.birthday) }
		XCTAssertEqual(anchor(photo(.day, on: day(2022, 8, 9))), day(2022, 8, 9))
		XCTAssertEqual(anchor(photo(.month, on: day(2021, 7, 20))), day(2021, 7, 1))
		XCTAssertEqual(anchor(photo(.month, on: day(2020, 3, 1))), birthday, "The month of birth starts on the birthday")
		XCTAssertEqual(anchor(photo(.month, on: day(2019, 12, 1))), day(2019, 12, 1), "An ultrasound stays before birth")
		XCTAssertEqual(anchor(photo(.year, on: day(2023, 1, 1))), day(2023, 1, 1))
		XCTAssertEqual(anchor(photo(.year, on: day(2020, 1, 1))), birthday, "The year of birth starts on the birthday")
		XCTAssertEqual(anchor(photo(.age, age: 0)), birthday)
		XCTAssertEqual(anchor(photo(.age, age: 2)), day(2022, 3, 15))
		XCTAssertNil(anchor(photo(.none)))
		XCTAssertNil(anchor(photo(.day)), "A precision without its value reads as undated")
	}

	func testAnAgePhotoMovesWithTheBirthday() {
		let atOne = photo(.age, age: 1)
		XCTAssertEqual(atOne.anchorDay(birthday: birthday), day(2021, 3, 15))
		XCTAssertEqual(atOne.anchorDay(birthday: day(2020, 2, 29)), day(2021, 2, 28), "A leap birthday turns one on February 28")
		let dayPhoto = photo(.day, on: day(2021, 2, 1))
		XCTAssertEqual(primary([atOne, dayPhoto]), atOne)
		XCTAssertEqual(primary([atOne, dayPhoto], born: day(2019, 12, 1)), dayPhoto)
	}

	// MARK: - Another day

	func testAnotherDayShowsTheLatestPhotoTakenByThenElseTheEarliest() {
		let baby = photo(.day, on: day(2021, 1, 1))
		let toddler = photo(.month, on: day(2023, 5, 20))
		let five = photo(.age, age: 5)
		let mia = person([five, baby, toddler])
		let shown = { (reference: CalendarDay) in mia.photo(on: reference, calendar: self.calendar) }
		XCTAssertEqual(shown(birthday), baby, "Before the first photo, the earliest one, so a born child keeps their face")
		XCTAssertEqual(shown(day(2021, 1, 1)), baby, "From the day it was taken")
		XCTAssertEqual(shown(day(2023, 4, 30)), baby, "Until the next one")
		XCTAssertEqual(shown(day(2023, 5, 1)), toddler, "A month shows from its first day")
		XCTAssertEqual(shown(day(2025, 3, 15)), five, "An age shows from that birthday")
		XCTAssertEqual(shown(day(2040, 1, 1)), five)
		XCTAssertNil(person([]).photo(on: day(2022, 6, 1), calendar: calendar))
	}

	// MARK: - Kept photos

	func testAPersonKeepsEachPhotoOnceAndAtMostTheLimit() {
		let photos = (0..<30).map { photo(.none, addedAt: TimeInterval($0), id: id($0)) }
		let kept = PersonPhoto.kept(photos + [photos[0]])
		XCTAssertEqual(kept, Array(photos.prefix(Constants.photosPerPersonLimit)))
	}
}
