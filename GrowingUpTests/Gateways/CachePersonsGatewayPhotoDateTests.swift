import XCTest

@testable import Core
@testable import GrowingUp

/// Dates nobody can know yet: a month, a year or an age that starts after today is never saved, before any file is
/// written, while one already stored that way saves as it is until its date or the birthday changes.
final class CachePersonsGatewayPhotoDateTests: XCTestCase {
	private var sut: CachePersonsGateway!
	private let coreDataGatewaySpy = PersonsGatewaySpy()
	private let imageStoreSpy = ImageStoreSpy()

	/// Born March 15, 2020, and looked at on November 28, 2026: an age of seven, December 2026 and the year 2027 all start
	/// after today, dates nobody can know yet, so none is saved, by an add or an edit, before any file is written; six,
	/// November and this year can be.
	func testAMonthAYearOrAnAgeAheadOfTodayIsRefusedBeforeAnyFileIsWritten() async throws {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		let noon = { (year: Int, month: Int, day: Int) in calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))! }
		let now = noon(2026, 11, 28)
		sut = CachePersonsGateway(coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy, calendar: calendar, now: { now })
		func draft(_ precision: PhotoDatePrecision, on takenDay: CalendarDay? = nil, age: Int? = nil) -> PersonPhotoDraft {
			PersonPhotoDraft(
				id: UUID(), appImage: PersonImage(uiImage: UIImage()), originalImage: PersonImage(uiImage: UIImage()), precision: precision,
				takenDay: takenDay, ageYears: age, source: .manual, addedAt: now)
		}
		func parameters(_ photos: [PersonPhotoDraft]) -> AddPersonParameters {
			var parameters = AddPersonParameters(
				name: "John", dayOfBirth: noon(2020, 3, 15), timeOfBirth: noon(2020, 3, 15), appImage: photos.last?.appImage,
				widgetImage: PersonImage(uiImage: UIImage()), isOnWidget: false)
			parameters.photos = photos
			return parameters
		}
		let stored = Person(
			id: UUID(), name: "John", birthday: noon(2020, 3, 15), appPicId: nil, widgetPicId: nil, isOnWidget: false, createdDate: now)
		coreDataGatewaySpy.library = [stored]
		let ahead = [
			("seven", draft(.age, age: 7)), ("December", draft(.month, on: CalendarDay(year: 2026, month: 12, day: 1))),
			("2027", draft(.year, on: CalendarDay(year: 2027, month: 1, day: 1)))
		]
		for (date, photo) in ahead {
			for save in ["add", "edit"] {
				do {
					if save == "add" {
						_ = try await sut.add(parameters: parameters([photo]))
					} else {
						_ = try await sut.edit(person: stored, with: parameters([photo]))
					}
					XCTFail("\(date) is refused by an \(save)")
				} catch {
					XCTAssertEqual(error as? CoreError, .invalidPhotoDate, "\(date), \(save)")
				}
			}
		}
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty, "No picture is written")
		XCTAssertTrue(imageStoreSpy.savedOriginals.isEmpty, "No original is written")
		XCTAssertFalse(coreDataGatewaySpy.addPersonCalled)
		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled)

		let reached = [
			draft(.age, age: 6), draft(.month, on: CalendarDay(year: 2026, month: 11, day: 1)), draft(.year, on: CalendarDay(year: 2026, month: 1, day: 1))
		]
		XCTAssertNoThrow(try parameters(reached).savedTimeline(replacing: [], now: now, calendar: calendar))
	}

	/// Dated at six on the sixth birthday in Tokyo, then opened in New York, where that birthday is still tomorrow: the age
	/// lies ahead of today here, yet a new name saves it as it is. Dated anew, or with another birthday, it is refused.
	func testAStoredAgeAheadOfTodaySavesAsItIsUntilItsDateOrTheBirthdayChanges() throws {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		let birthday = calendar.date(from: DateComponents(year: 2020, month: 11, day: 29, hour: 12))!
		let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 12))!
		let atSix = PersonPhoto(id: UUID(), appPicId: UUID(), precision: .age, ageYears: 6, source: .manual, addedAt: now)
		XCTAssertTrue(
			atSix.hasApproximateDateAhead(
				of: .today(now: now, calendar: calendar), birthday: CalendarDay(date: birthday, calendar: calendar), calendar: calendar))
		var renamed = AddPersonParameters(
			name: "Johnny", dayOfBirth: birthday, timeOfBirth: birthday, appImage: PersonImage(id: atSix.appPicId), widgetImage: nil,
			isOnWidget: false, photos: [PersonPhotoDraft(atSix)])

		XCTAssertNoThrow(try renamed.savedTimeline(replacing: [atSix], storedBirthday: birthday, now: now, calendar: calendar))
		XCTAssertThrowsError(try renamed.savedTimeline(replacing: [], storedBirthday: birthday, now: now, calendar: calendar)) {
			XCTAssertEqual($0 as? CoreError, .invalidPhotoDate, "A new photo")
		}
		let anotherBirthday = calendar.date(from: DateComponents(year: 2020, month: 11, day: 30, hour: 12))!
		XCTAssertThrowsError(try renamed.savedTimeline(replacing: [atSix], storedBirthday: anotherBirthday, now: now, calendar: calendar)) {
			XCTAssertEqual($0 as? CoreError, .invalidPhotoDate, "Another birthday")
		}
		var redated = PersonPhotoDraft(atSix)
		redated.ageYears = 7
		renamed.photos = [redated]
		XCTAssertThrowsError(try renamed.savedTimeline(replacing: [atSix], storedBirthday: birthday, now: now, calendar: calendar)) {
			XCTAssertEqual($0 as? CoreError, .invalidPhotoDate, "Dated anew")
		}
	}
}
