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
	private let today = CalendarDay(year: 2026, month: 11, day: 28)

	private func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay {
		CalendarDay(year: year, month: month, day: day)
	}

	private func photo(
		_ precision: PhotoDatePrecision, on takenDay: CalendarDay? = nil, age: Int? = nil, added: TimeInterval = 0, id: UUID = UUID()
	) -> PersonPhoto {
		PersonPhoto(
			id: id, appPicId: UUID(), precision: precision, takenDay: takenDay, ageYears: age,
			source: precision == .none ? .unspecified : .manual, addedAt: Date(timeIntervalSince1970: added))
	}

	/// Born at 21:00 on `birthday`, late in the day, which still counts as the day of birth.
	private func person(_ photos: [PersonPhoto], born: CalendarDay? = nil) -> Person {
		Person(
			id: UUID(), name: "Mia", birthday: (born ?? birthday).startOfDay(in: calendar).addingTimeInterval(21 * 3600), appPicId: nil,
			widgetPicId: nil, isOnWidget: false, createdDate: .distantPast, photos: photos)
	}

	private func id(_ last: Int) -> UUID {
		UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", last)) ?? UUID()
	}

	// MARK: - Primary photo

	func testTheLatestDatedPhotoIsPrimaryAndUndatedPhotosFollowTheTimeline() {
		let first = photo(.day, on: day(2021, 1, 1), added: 3)
		let latest = photo(.day, on: day(2024, 6, 1), added: 1)
		let middle = photo(.year, on: day(2022, 1, 1), added: 2)
		let screenshot = photo(.none, added: 10)
		let mia = person([screenshot, latest, first, middle])
		XCTAssertEqual(mia.primaryPhoto(today: today, calendar: calendar), latest, "An undated photo added later takes nobody's place")
		XCTAssertEqual(mia.timelinePhotos(today: today, calendar: calendar), [first, middle, latest, screenshot])
	}

	func testWithoutDatedPhotosTheUndatedPhotoAddedLastIsPrimary() {
		let legacy = PersonPhoto.legacy(appPicId: UUID(), originalPicId: nil, appPicCrop: nil, addedAt: Date(timeIntervalSince1970: 1))
		XCTAssertEqual(person([legacy]).primaryPhoto(today: today, calendar: calendar), legacy, "A photo saved before timelines")
		XCTAssertEqual(legacy.source, .legacy)
		let newer = photo(.none, added: 5)
		XCTAssertEqual(
			person([newer, legacy]).primaryPhoto(today: today, calendar: calendar), legacy, "A later undated screenshot takes nobody's place")
		XCTAssertEqual(person([newer, legacy]).timelinePhotos(today: today, calendar: calendar), [legacy, newer])
		let other = photo(.none, added: 1)
		XCTAssertEqual(person([newer, other]).primaryPhoto(today: today, calendar: calendar), newer)
		XCTAssertNil(person([]).primaryPhoto(today: today, calendar: calendar))
	}

	// MARK: - The photo of an upgraded library

	func testAnOlderPhotoAddedAfterAnUpgradeNeverReplacesTheLegacyPhoto() {
		let legacy = PersonPhoto.legacy(appPicId: UUID(), originalPicId: nil, appPicCrop: nil, addedAt: Date(timeIntervalSince1970: 1))
		let baby = photo(.day, on: day(2020, 6, 1), added: 100)
		let mia = person([legacy, baby])
		XCTAssertEqual(mia.primaryPhoto(today: today, calendar: calendar), legacy, "The photo shown before the upgrade stays")
		XCTAssertEqual(mia.photo(for: today, today: today, calendar: calendar), legacy)
		XCTAssertEqual(mia.photo(for: day(2020, 7, 1), today: today, calendar: calendar), baby, "Scrubbing back shows the baby photo")
		XCTAssertEqual(mia.photo(for: day(2020, 4, 1), today: today, calendar: calendar), legacy, "Before the first dated photo")
		let future = photo(.day, on: day(2030, 1, 1), added: 100)
		XCTAssertEqual(person([legacy, future]).primaryPhoto(today: today, calendar: calendar), future, "Ranked by its own day, ahead of today")
	}

	func testAPhotoTakenTodayReplacesTheLegacyPhoto() {
		let legacy = PersonPhoto.legacy(appPicId: UUID(), originalPicId: nil, appPicCrop: nil, addedAt: Date(timeIntervalSince1970: 1))
		let fresh = photo(.day, on: today, added: 100)
		XCTAssertEqual(person([legacy, fresh]).primaryPhoto(today: today, calendar: calendar), fresh)
		var dated = legacy
		dated.precision = .year
		dated.takenDay = day(2021, 1, 1)
		dated.source = .manual
		let baby = photo(.day, on: day(2022, 6, 1), added: 100)
		XCTAssertEqual(person([dated, baby]).primaryPhoto(today: today, calendar: calendar), baby, "Once dated, the usual rules apply")
	}

	func testALegacyPhotoTakenOverOnOneDayStaysUndatedOnTheNext() {
		let legacy = PersonPhoto.legacy(appPicId: UUID(), originalPicId: nil, appPicCrop: nil, addedAt: Date(timeIntervalSince1970: 1))
		let fresh = photo(.day, on: today, added: 100)
		let tomorrow = today.adding(days: 1)
		XCTAssertEqual(
			person([legacy, fresh]).primaryPhoto(today: tomorrow, calendar: calendar), legacy,
			"Unsettled, the legacy photo counts as taken on every new day")

		let settled = PersonPhoto.settlingLegacy([legacy, fresh], birthday: birthday, today: today, calendar: calendar)

		XCTAssertEqual(settled.map(\.id), [legacy.id, fresh.id])
		XCTAssertEqual(settled.first?.source, .unspecified)
		XCTAssertEqual(settled.last, fresh)
		for later in [tomorrow, today.adding(days: 30)] {
			XCTAssertEqual(person(settled).primaryPhoto(today: later, calendar: calendar), fresh, "The newer photo stays primary on \(later)")
		}
		let baby = photo(.day, on: day(2021, 6, 1), added: 100)
		XCTAssertEqual(
			PersonPhoto.settlingLegacy([legacy, baby], birthday: birthday, today: today, calendar: calendar), [legacy, baby],
			"While the legacy photo still stands for the person, it stays as it is")
	}

	func testOnlyARealAgeIsAConsistentDate() {
		XCTAssertTrue(photo(.age, age: 0).hasConsistentDate)
		XCTAssertTrue(photo(.age, age: PersonPhoto.maximumAgeYears).hasConsistentDate)
		XCTAssertFalse(photo(.age, age: PersonPhoto.maximumAgeYears + 1).hasConsistentDate)
		XCTAssertFalse(photo(.age, age: -1).hasConsistentDate)
		XCTAssertFalse(photo(.age).hasConsistentDate)
		XCTAssertFalse(photo(.day).hasConsistentDate)
		XCTAssertTrue(photo(.none).hasConsistentDate)
	}

	func testADayTheCalendarLacksIsNoConsistentDate() {
		let february30 = day(2025, 2, 30)
		XCTAssertFalse(photo(.day, on: february30).hasConsistentDate, "A taken day February lacks")
		XCTAssertFalse(photo(.month, on: february30).hasConsistentDate)
		XCTAssertFalse(photo(.year, on: day(2025, 13, 1)).hasConsistentDate)
		var recorded = photo(.day, on: day(2025, 2, 28))
		recorded.exifDay = february30
		XCTAssertFalse(recorded.hasConsistentDate, "A capture day February lacks")
		var undated = photo(.none)
		undated.exifDay = february30
		XCTAssertFalse(undated.hasConsistentDate, "even on an undated photo")
		recorded.exifDay = day(2024, 2, 29)
		XCTAssertTrue(recorded.hasConsistentDate, "A leap day is a real day")
		XCTAssertTrue(photo(.day, on: day(2024, 2, 29)).hasConsistentDate)
	}

	// MARK: - A capture day ahead of today

	/// A photo taken in Tokyo just after midnight on May 10 is a May 10 photo even when it is added in New York, where it
	/// is still May 9; it is already the latest that evening, so midnight never hands its place to a photo taken here on
	/// May 9, nor the widget picture with it.
	func testACaptureDayAheadOfTodayIsTheLatestAlreadyAndStaysSoAtMidnight() {
		let may9 = day(2026, 5, 9)
		let may10 = day(2026, 5, 10)
		let tokyo = photo(.day, on: may10, added: 1)
		let local = photo(.day, on: may9, added: 2)
		let photos = [tokyo, local]

		XCTAssertEqual(tokyo.anchorDay(birthday: birthday, today: may9, calendar: calendar), may9, "It shows from today, not before")
		XCTAssertEqual(tokyo.unclampedAnchorDay(birthday: birthday, calendar: calendar), may10)
		XCTAssertEqual(
			PersonPhoto.primary(of: photos, birthday: birthday, today: may9, calendar: calendar), tokyo,
			"Taken later than the local photo, though added before it")
		XCTAssertEqual(PersonPhoto.primary(of: photos, birthday: birthday, today: may10, calendar: calendar), tokyo, "No flip at midnight")
		XCTAssertEqual(
			PersonPhoto.timeline(of: photos, birthday: birthday, today: may9, calendar: calendar), [local, tokyo],
			"The timeline ends on the primary photo")
		XCTAssertEqual(
			PersonPhoto.photo(on: may9, of: photos, birthday: birthday, today: may9, calendar: calendar), tokyo,
			"Today shows the primary photo")
		XCTAssertEqual(PersonPhoto.photo(on: may9, of: photos, birthday: birthday, today: may10, calendar: calendar), local, "Looking back")
	}

	func testPhotosTakenOnTheSameDayAheadOfTodayStillOrderByWhenTheyWereAdded() {
		let may9 = day(2026, 5, 9)
		let earlier = photo(.day, on: day(2026, 5, 10), added: 1)
		let later = photo(.day, on: day(2026, 5, 10), added: 2)
		XCTAssertEqual(PersonPhoto.primary(of: [later, earlier], birthday: birthday, today: may9, calendar: calendar), later)
		let legacy = PersonPhoto.legacy(appPicId: UUID(), originalPicId: nil, appPicCrop: nil, addedAt: Date(timeIntervalSince1970: 0))
		XCTAssertEqual(
			PersonPhoto.primary(of: [legacy, earlier], birthday: birthday, today: may9, calendar: calendar), earlier,
			"A photo taken ahead of today, added after the legacy photo, stands for the person, as one taken today does")
	}

	func testAnAgeBeyondAnyLifetimeStaysOnTheTimelineWithoutOverflowing() {
		let ancient = photo(.age, age: Int.max)
		XCTAssertEqual(ancient.anchorDay(birthday: birthday, today: today, calendar: calendar), today)
		let negative = photo(.age, age: Int.min)
		XCTAssertEqual(negative.anchorDay(birthday: birthday, today: today, calendar: calendar), birthday)
		let oldest = photo(.age, age: PersonPhoto.maximumAgeYears)
		XCTAssertEqual(oldest.anchorDay(birthday: birthday, today: day(9999, 12, 31), calendar: calendar), day(2220, 3, 15))
	}

	func testPhotosOfOneDayOrderByWhenTheyWereAddedThenByIdentity() {
		let earlier = photo(.day, on: day(2024, 6, 1), added: 1, id: id(9))
		let later = photo(.day, on: day(2024, 6, 1), added: 2, id: id(1))
		XCTAssertEqual(person([later, earlier]).primaryPhoto(today: today, calendar: calendar), later)
		let twin = photo(.day, on: day(2024, 6, 1), added: 2, id: id(2))
		XCTAssertEqual(person([twin, later, earlier]).timelinePhotos(today: today, calendar: calendar), [earlier, later, twin])
		XCTAssertEqual(person([twin, later]).primaryPhoto(today: today, calendar: calendar), twin)
		let undatedTwin = photo(.none, added: 2, id: id(3))
		let undated = photo(.none, added: 2, id: id(4))
		XCTAssertEqual(person([undated, undatedTwin]).primaryPhoto(today: today, calendar: calendar), undated)
	}

	// MARK: - Anchor days

	func testApproximateDatesStartAtTheirPeriodButNeverBeforeBirth() {
		let anchor = { (photo: PersonPhoto) in photo.anchorDay(birthday: self.birthday, today: self.today, calendar: self.calendar) }
		XCTAssertEqual(anchor(photo(.day, on: day(2022, 8, 9))), day(2022, 8, 9))
		XCTAssertEqual(anchor(photo(.month, on: day(2021, 7, 20))), day(2021, 7, 1))
		XCTAssertEqual(anchor(photo(.month, on: day(2020, 3, 1))), birthday, "The month of birth starts on the birthday")
		XCTAssertEqual(anchor(photo(.year, on: day(2023, 1, 1))), day(2023, 1, 1))
		XCTAssertEqual(anchor(photo(.year, on: day(2020, 1, 1))), birthday, "The year of birth starts on the birthday")
		XCTAssertEqual(anchor(photo(.age, age: 0)), birthday)
		XCTAssertEqual(anchor(photo(.age, age: 2)), day(2022, 3, 15))
		XCTAssertEqual(anchor(photo(.day, on: day(2027, 1, 1))), today, "A photo never shows from after today")
		XCTAssertEqual(anchor(photo(.age, age: 9)), today)
		XCTAssertNil(anchor(photo(.none)))
		let incomplete = photo(.day)
		XCTAssertTrue(incomplete.isDated)
		XCTAssertNil(anchor(incomplete), "A precision without its value reads as undated")
		XCTAssertEqual(person([incomplete, photo(.day, on: day(2022, 1, 1))]).timelinePhotos(today: today, calendar: calendar).last, incomplete)
	}

	func testAnAgePhotoMovesWithTheBirthday() {
		let atOne = photo(.age, age: 1)
		let anchor = { (born: CalendarDay) in atOne.anchorDay(birthday: born, today: self.today, calendar: self.calendar) }
		XCTAssertEqual(anchor(birthday), day(2021, 3, 15))
		XCTAssertEqual(anchor(day(2020, 1, 10)), day(2021, 1, 10))
		XCTAssertEqual(anchor(day(2020, 2, 29)), day(2021, 2, 28), "A leap birthday turns one on February 28")
		let dayPhoto = photo(.day, on: day(2021, 2, 1))
		XCTAssertEqual(person([atOne, dayPhoto]).primaryPhoto(today: today, calendar: calendar), atOne)
		XCTAssertEqual(person([atOne, dayPhoto], born: day(2019, 12, 1)).primaryPhoto(today: today, calendar: calendar), dayPhoto)
	}

	// MARK: - Reference day

	func testTheReferenceDayShowsTheLatestPhotoTakenByThen() {
		let baby = photo(.day, on: day(2021, 1, 1), added: 1)
		let toddler = photo(.month, on: day(2023, 5, 20), added: 2)
		let five = photo(.age, age: 5, added: 3)
		let mia = person([five, baby, toddler])
		let shown = { (reference: CalendarDay) in mia.photo(for: reference, today: self.today, calendar: self.calendar) }
		XCTAssertNil(shown(day(2020, 3, 14)), "Nobody before birth")
		XCTAssertEqual(shown(birthday), baby, "Before the first photo, the earliest one, so a born child keeps their face")
		XCTAssertEqual(shown(day(2021, 1, 1)), baby, "From the day it was taken")
		XCTAssertEqual(shown(day(2023, 4, 30)), baby, "Until the next one")
		XCTAssertEqual(shown(day(2023, 5, 1)), toddler, "A month shows from its first day")
		XCTAssertEqual(shown(day(2025, 3, 14)), toddler)
		XCTAssertEqual(shown(day(2025, 3, 15)), five, "An age shows from that birthday")
		XCTAssertEqual(shown(today), five)
		XCTAssertEqual(shown(day(2040, 1, 1)), five, "The future shows the primary photo")
	}

	func testAnUndatedPhotoStandsInOnlyWhereNoDatedPhotoCan() {
		let baby = photo(.day, on: day(2021, 1, 1), added: 1)
		let screenshot = photo(.none, added: 9)
		let mia = person([baby, screenshot])
		let shown = { (reference: CalendarDay) in mia.photo(for: reference, today: self.today, calendar: self.calendar) }
		XCTAssertEqual(shown(day(2020, 6, 1)), screenshot, "Before the first dated photo")
		XCTAssertEqual(shown(day(2022, 6, 1)), baby)
		XCTAssertEqual(shown(today), baby, "Today shows the primary photo, which is dated")
		XCTAssertNil(shown(day(2019, 6, 1)))

		let undatedOnly = person([screenshot, photo(.none, added: 1)])
		XCTAssertEqual(undatedOnly.photo(for: day(2022, 6, 1), today: today, calendar: calendar), screenshot)
		XCTAssertEqual(undatedOnly.photo(for: today, today: today, calendar: calendar), screenshot)
		XCTAssertNil(person([]).photo(for: day(2022, 6, 1), today: today, calendar: calendar))
	}

	func testAnEditedBirthdayMovesAnAgePhotoAcrossTheReferenceDay() {
		let atTwo = photo(.age, age: 2, added: 2)
		let dayPhoto = photo(.day, on: day(2022, 1, 1), added: 1)
		let reference = day(2022, 2, 1)
		XCTAssertEqual(person([atTwo, dayPhoto]).photo(for: reference, today: today, calendar: calendar), dayPhoto)
		XCTAssertEqual(person([atTwo, dayPhoto], born: day(2020, 1, 20)).photo(for: reference, today: today, calendar: calendar), atTwo)
	}

	func testATimelinePhotoAloneCountsAsAPhoto() {
		XCTAssertFalse(person([]).hasPhoto)
		XCTAssertTrue(person([photo(.none)]).hasPhoto)
	}
}

/// A primary photo midnight never changes, and ages on calendars whose years are not Gregorian ones.
extension PersonPhotoTimelineTests {
	// MARK: - Midnight never changes the primary photo

	/// A photo taken in Tokyo the day after today here, an age reached this year, a month, a year and a day here: the one
	/// that stands for the person is the same today, tomorrow and a month on, and so is the order of the timeline, so the
	/// app, which saved its main picture today, and the widget, which reads the timeline tomorrow, agree.
	func testThePrimaryPhotoAndTheTimelineAreTheSameOnEveryLaterDay() {
		let yesterday = photo(.day, on: day(2026, 11, 27), added: 6)
		let atSix = photo(.age, age: 6, added: 5)
		let november = photo(.month, on: day(2026, 11, 1), added: 4)
		let thisYear = photo(.year, on: day(2026, 1, 1), added: 3)
		let takenToday = photo(.day, on: today, added: 1)
		let tokyo = photo(.day, on: day(2026, 11, 29), added: 2)
		let screenshot = photo(.none, added: 7)
		let photos = [yesterday, atSix, november, thisYear, takenToday, tokyo, screenshot]
		let later = [today.adding(days: 1), today.adding(days: 30)]

		XCTAssertEqual(PersonPhoto.primary(of: photos, birthday: birthday, today: today, calendar: calendar), tokyo)
		XCTAssertEqual(PersonPhoto.primary(of: photos.filter { $0 != tokyo }, birthday: birthday, today: today, calendar: calendar), takenToday)
		for subset in [photos, photos.filter { $0 != tokyo }, photos.filter { $0 != tokyo && $0 != takenToday }, [atSix, thisYear]] {
			let primary = PersonPhoto.primary(of: subset, birthday: birthday, today: today, calendar: calendar)
			let timeline = PersonPhoto.timeline(of: subset, birthday: birthday, today: today, calendar: calendar)
			for laterDay in later {
				XCTAssertEqual(PersonPhoto.primary(of: subset, birthday: birthday, today: laterDay, calendar: calendar), primary, "\(laterDay)")
				XCTAssertEqual(PersonPhoto.timeline(of: subset, birthday: birthday, today: laterDay, calendar: calendar), timeline, "\(laterDay)")
			}
		}
		XCTAssertEqual(
			PersonPhoto.timeline(of: photos, birthday: birthday, today: today, calendar: calendar),
			[thisYear, atSix, november, yesterday, takenToday, tokyo, screenshot])
	}

	/// Dated at six while the person is six, then the birthday moves a year later, as a store written before the editor
	/// brought such an age down could hold: the age ranks by the birthday that reaches it, in March, so it stays where it
	/// is from one midnight to the next rather than creep past the photo taken today one day and stay there.
	func testAnAgeAheadOfTodayRanksByItsOwnDayOnEveryDay() {
		let atSix = photo(.age, age: 6, added: 1)
		let takenToday = photo(.day, on: today, added: 2)
		let baby = photo(.day, on: day(2021, 6, 1), added: 3)
		let photos = [takenToday, atSix, baby]
		XCTAssertEqual(PersonPhoto.primary(of: photos, birthday: birthday, today: today, calendar: calendar), takenToday, "Six since March")

		let younger = day(2021, 3, 15)
		XCTAssertEqual(atSix.unclampedAnchorDay(birthday: younger, calendar: calendar), day(2027, 3, 15), "Six lies ahead now")
		XCTAssertTrue(atSix.hasApproximateDateAhead(of: today, birthday: younger, calendar: calendar), "No save accepts it so")
		XCTAssertFalse(atSix.hasApproximateDateAhead(of: today, birthday: birthday, calendar: calendar))
		XCTAssertFalse(photo(.day, on: day(2026, 11, 29)).hasApproximateDateAhead(of: today, birthday: younger, calendar: calendar))
		for laterDay in [today, today.adding(days: 1), today.adding(days: 30), day(2027, 3, 15)] {
			XCTAssertEqual(PersonPhoto.primary(of: photos, birthday: younger, today: laterDay, calendar: calendar), atSix, "\(laterDay)")
			XCTAssertEqual(PersonPhoto.timeline(of: photos, birthday: younger, today: laterDay, calendar: calendar), [baby, takenToday, atSix])
		}
		XCTAssertEqual(
			PersonPhoto.photo(on: day(2026, 11, 27), of: photos, birthday: younger, today: today, calendar: calendar), baby,
			"Yesterday still shows the photo taken by then")

		let atFive = photo(.age, age: 5, added: 1, id: atSix.id)
		XCTAssertEqual(
			PersonPhoto.primary(of: [takenToday, atFive, baby], birthday: younger, today: today, calendar: calendar), takenToday,
			"Brought down to the age reached, the photo taken today stands for the person")
	}

	// MARK: - Other calendars

	/// Born on January 1, 2000, the person is 27 on September 1, 2026 by the Islamic calendar, which turned them 27 on
	/// March 13, 2026: a photo dated at 27 shows from that day, not from the Gregorian 27th birthday a year later.
	func testAnAgeStartsOnTheAnniversaryTheDevicesCalendarCounts() {
		var islamic = Calendar(identifier: .islamicCivil)
		islamic.timeZone = .gmt
		let born = day(2000, 1, 1)
		let september = day(2026, 9, 1)
		let birthDate = born.startOfDay(in: islamic).addingTimeInterval(12 * 3600)
		XCTAssertEqual(islamic.dateComponents([.year], from: birthDate, to: september.endOfDay(in: islamic)).year, 27)
		XCTAssertEqual(born.adding(years: 27, calendar: islamic), day(2026, 3, 13))
		XCTAssertEqual(born.adding(years: 27, calendar: calendar), day(2027, 1, 1), "Gregorian years stay as they were")
		XCTAssertEqual(day(2020, 2, 29).adding(years: 1, calendar: calendar), day(2021, 2, 28))

		let atTwentySeven = photo(.age, age: 27, added: 2)
		let january = photo(.day, on: day(2026, 1, 1), added: 1)
		let photos = [atTwentySeven, january]
		XCTAssertEqual(atTwentySeven.anchorDay(birthday: born, today: september, calendar: islamic), day(2026, 3, 13))
		XCTAssertEqual(PersonPhoto.primary(of: photos, birthday: born, today: september, calendar: islamic), atTwentySeven)
		XCTAssertEqual(PersonPhoto.photo(on: september, of: photos, birthday: born, today: september, calendar: islamic), atTwentySeven)
		let december = day(2026, 12, 1)
		XCTAssertEqual(
			PersonPhoto.photo(on: september, of: photos, birthday: born, today: december, calendar: islamic), atTwentySeven,
			"Looking back, the age shows from the Islamic anniversary")
		XCTAssertEqual(PersonPhoto.photo(on: day(2026, 3, 12), of: photos, birthday: born, today: december, calendar: islamic), january)
		XCTAssertEqual(PersonPhoto.timeline(of: photos, birthday: born, today: december, calendar: islamic), [january, atTwentySeven])
	}
}
