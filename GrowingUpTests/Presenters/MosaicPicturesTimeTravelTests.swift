import Core
import UIKit
import XCTest

@testable import GrowingUp

/// The mosaic on another day: each tile shows the photo of that day, a person not yet born keeps their place as their
/// monogram, and a person without a photo timeline keeps the pictures they have.
@MainActor
final class MosaicPicturesTimeTravelTests: XCTestCase {
	private let today = CalendarDay(year: 2026, month: 11, day: 28)

	func testTheCandidatesFollowTheDay() {
		let earlier = photo(CalendarDay(year: 2021, month: 6, day: 1))
		let later = photo(CalendarDay(year: 2024, month: 1, day: 10))
		var person = child
		person.photos = [earlier, later]
		person.appPicId = later.appPicId
		XCTAssertEqual(
			PersonPictureCandidates.ids(of: person, on: nil, today: today), [later.appPicId, person.widgetPicId].compactMap { $0 },
			"Today: the primary photo, then the widget picture")
		XCTAssertEqual(PersonPictureCandidates.ids(of: person, on: CalendarDay(year: 2022, month: 3, day: 1), today: today), [earlier.appPicId])
		XCTAssertEqual(PersonPictureCandidates.ids(of: person, on: CalendarDay(year: 2019, month: 3, day: 1), today: today), [], "Not born yet")
		var legacy = child
		legacy.photos = []
		XCTAssertEqual(
			PersonPictureCandidates.ids(of: legacy, on: CalendarDay(year: 2022, month: 3, day: 1), today: today),
			[legacy.appPicId, legacy.widgetPicId].compactMap { $0 }, "Without a timeline, a person keeps their pictures on any day")
	}

	func testEachTileLoadsThePhotoOfTheDayAndTheUnbornShowTheirMonogram() async throws {
		let earlier = photo(CalendarDay(year: 2021, month: 6, day: 1))
		let later = photo(CalendarDay(year: 2024, month: 1, day: 10))
		var person = child
		person.photos = [earlier, later]
		person.appPicId = later.appPicId
		var requests: [UUID] = []
		let presenter = MosaicPicturesPresenter(loadThumbnail: { picture, _ in
			requests.append(picture.id)
			return TileThumbnail(image: Self.picture(), isFromCache: false)
		})
		await presenter.load([person], referenceDay: CalendarDay(year: 2022, month: 3, day: 1), today: today)
		XCTAssertEqual(presenter.picture(for: person)?.pictureID, earlier.appPicId)
		await presenter.load([person], referenceDay: CalendarDay(year: 2019, month: 3, day: 1), today: today)
		let monogram = try XCTUnwrap(presenter.picture(for: person))
		XCTAssertNil(monogram.pictureID, "Before birth the tile shows the monogram, never a later photo")
		await presenter.load([person], referenceDay: nil, today: today)
		XCTAssertEqual(presenter.picture(for: person)?.pictureID, later.appPicId)
		XCTAssertEqual(requests, [earlier.appPicId, later.appPicId])
	}

	/// Scrubbed back to March 2022, the first tile waits on the photo of that day while the second person, born in 2023,
	/// is not born yet: their portrait leaves the tile at once, never shown before their birth while the first one loads,
	/// and their monogram follows.
	func testAnUnbornTileDropsItsPortraitBeforeTheTilesAheadOfItHaveLoaded() async throws {
		let earlier = photo(CalendarDay(year: 2021, month: 6, day: 1))
		let later = photo(CalendarDay(year: 2024, month: 1, day: 10))
		var first = child
		first.photos = [earlier, later]
		first.appPicId = later.appPicId
		var unborn = Person.createPerson()
		unborn.birthday = CalendarDay(year: 2023, month: 4, day: 1).startOfDay().addingTimeInterval(8 * 3600)
		unborn.photos = []
		var isHeld = false
		var held: CheckedContinuation<Void, Never>?
		let presenter = MosaicPicturesPresenter(loadThumbnail: { _, _ in
			if isHeld { await withCheckedContinuation { held = $0 } }
			return TileThumbnail(image: Self.picture(), isFromCache: false)
		})
		await presenter.load([first, unborn], referenceDay: nil, today: today)
		XCTAssertEqual(presenter.picture(for: unborn)?.pictureID, unborn.appPicId, "Today the tile shows their portrait")

		isHeld = true
		let loading = Task { await presenter.load([first, unborn], referenceDay: CalendarDay(year: 2022, month: 3, day: 1), today: today) }
		while held == nil { await Task.yield() }
		XCTAssertNil(presenter.picture(for: unborn), "Not born yet, the portrait is gone while the first tile still loads")
		XCTAssertEqual(presenter.picture(for: first)?.pictureID, later.appPicId, "The first tile keeps its photo until the next one loads")

		held?.resume()
		await loading.value
		XCTAssertEqual(presenter.picture(for: first)?.pictureID, earlier.appPicId)
		let monogram = try XCTUnwrap(presenter.picture(for: unborn))
		XCTAssertNil(monogram.pictureID, "Then the monogram")
	}

	func testAPhotoOfTheDayThatFailsGivesWayToTheMonogramAndIsRetriedOnTheSameDay() async throws {
		let earlier = photo(CalendarDay(year: 2021, month: 6, day: 1))
		let later = photo(CalendarDay(year: 2024, month: 1, day: 10))
		var person = child
		person.photos = [earlier, later]
		person.appPicId = later.appPicId
		var failing = true
		var requests: [UUID] = []
		let presenter = MosaicPicturesPresenter(loadThumbnail: { picture, _ in
			requests.append(picture.id)
			if failing { throw CoreError.missingValue }
			return TileThumbnail(image: Self.picture(), isFromCache: false)
		})
		let day = CalendarDay(year: 2022, month: 3, day: 1)
		await presenter.load([person], referenceDay: day, today: today)
		XCTAssertNil(try XCTUnwrap(presenter.picture(for: person)).pictureID, "Not another day's photo")
		failing = false
		await presenter.retryFailedPictures()
		XCTAssertEqual(presenter.picture(for: person)?.pictureID, earlier.appPicId)
		XCTAssertEqual(requests, [earlier.appPicId, earlier.appPicId])
	}

	func testTheTilesCountDaysInTheReferenceClocksTimeZone() async throws {
		// Born at 22:00 UTC on June 2, 2020, which is already June 3 in Moscow.
		var person = Person.createPerson()
		person.birthday = Date(timeIntervalSince1970: 1_591_135_200)
		person.photos = []
		func presenter(in timeZone: TimeZone) -> MosaicPicturesPresenter {
			var calendar = Calendar(identifier: .gregorian)
			calendar.timeZone = timeZone
			return MosaicPicturesPresenter(
				loadThumbnail: { _, _ in TileThumbnail(image: Self.picture(), isFromCache: false) }, calendar: calendar)
		}
		let day = CalendarDay(year: 2020, month: 6, day: 2)
		let utc = presenter(in: TimeZone(secondsFromGMT: 0)!)
		await utc.load([person], referenceDay: day, today: today)
		XCTAssertNotNil(try XCTUnwrap(utc.picture(for: person)).pictureID, "In UTC the person was born that day")
		let moscow = presenter(in: TimeZone(secondsFromGMT: 3 * 3600)!)
		await moscow.load([person], referenceDay: day, today: today)
		XCTAssertNil(try XCTUnwrap(moscow.picture(for: person)).pictureID, "In Moscow they were born the day after")
	}

	func testTheRequestChangesWhenMidnightMovesToday() {
		let persons = [child]
		let before = MosaicPicturesRequest(persons: persons, referenceDay: nil, today: today, calendarIdentity: "gregorian GMT")
		let after = MosaicPicturesRequest(
			persons: persons, referenceDay: nil, today: CalendarDay(year: 2026, month: 11, day: 29), calendarIdentity: "gregorian GMT")
		XCTAssertNotEqual(before, after, "A new today reloads the tiles, whose primary photo may change with it")
	}

	/// A new time zone on the same day changes what the clock publishes, and so the request, as it can move a photo dated
	/// by age to another day.
	func testTheClockPublishesANewTimeZoneOnTheSameDay() throws {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		let clock = ReferenceClock.ephemeral(now: { Date(timeIntervalSince1970: 1_795_867_200) }, calendar: calendar)
		let before = clock.calendarIdentity
		let zone = NSTimeZone.default
		defer { NSTimeZone.default = zone }
		NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
		let autoupdating = ReferenceClock.ephemeral(now: { Date(timeIntervalSince1970: 1_795_867_200) }, calendar: .autoupdatingCurrent)
		let inLosAngeles = autoupdating.calendarIdentity
		NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
		autoupdating.refreshToday()

		XCTAssertEqual(before, "gregorian GMT")
		XCTAssertNotEqual(autoupdating.calendarIdentity, inLosAngeles, "Same day, new time zone")
		XCTAssertEqual(autoupdating.today, CalendarDay(year: 2026, month: 11, day: 28))
	}

	/// Born at 00:30 UTC on June 15, 2010, with a photo dated at ten and one taken on June 14, 2020, added later: in UTC,
	/// where the person was saved, ten falls on June 15, 2020, so that photo is primary and the widget was framed from it.
	/// In Los Angeles the person was born on June 14, so the June 14 photo would rank last; the app keeps the photo stored
	/// as primary, which the widget shows, today and on any later day, while an earlier day still shows its own photo.
	func testAfterAFlightWestTheAppKeepsThePhotoTheWidgetShows() throws {
		var utc = Calendar(identifier: .gregorian)
		utc.timeZone = .gmt
		var losAngeles = Calendar(identifier: .gregorian)
		losAngeles.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
		let added = Date(timeIntervalSince1970: 1_700_000_000)
		let baby = PersonPhoto(
			id: UUID(), appPicId: UUID(), precision: .day, takenDay: CalendarDay(year: 2011, month: 1, day: 1), addedAt: added)
		let atTen = PersonPhoto(id: UUID(), appPicId: UUID(), precision: .age, ageYears: 10, addedAt: added.addingTimeInterval(1))
		let june14 = PersonPhoto(
			id: UUID(), appPicId: UUID(), precision: .day, takenDay: CalendarDay(year: 2020, month: 6, day: 14), addedAt: added.addingTimeInterval(2))
		var person = Person.createPerson()
		person.birthday = try XCTUnwrap(utc.date(from: DateComponents(year: 2010, month: 6, day: 15, minute: 30)))
		person.photos = [baby, atTen, june14]
		XCTAssertEqual(
			PersonPhoto.primary(of: person.photos, birthday: person.birthDay(in: utc), today: today, calendar: utc), atTen,
			"Saved in UTC with the photo at ten as primary")
		person.appPicId = atTen.appPicId
		XCTAssertEqual(person.birthDay(in: losAngeles), CalendarDay(year: 2010, month: 6, day: 14))
		XCTAssertEqual(
			PersonPhoto.primary(of: person.photos, birthday: person.birthDay(in: losAngeles), today: today, calendar: losAngeles), june14,
			"Ranked anew in Los Angeles, the June 14 photo would win")

		let later = today.adding(days: 40)
		XCTAssertEqual(person.primaryPhoto(today: today, calendar: losAngeles), atTen)
		XCTAssertEqual(person.photo(for: today, today: today, calendar: losAngeles), atTen)
		XCTAssertEqual(person.photo(for: later, today: today, calendar: losAngeles), atTen)
		XCTAssertEqual(
			PersonPictureCandidates.ids(of: person, on: nil, today: today, calendar: losAngeles), [atTen.appPicId, person.widgetPicId].compactMap { $0 },
			"The app shows the photo the widget was framed from")
		XCTAssertEqual(PersonPictureCandidates.ids(of: person, on: later, today: today, calendar: losAngeles), [atTen.appPicId])
		XCTAssertEqual(
			PersonPictureCandidates.ids(of: person, on: CalendarDay(year: 2015, month: 1, day: 1), today: today, calendar: losAngeles), [baby.appPicId],
			"An earlier day still shows the photo taken by then")

		person.appPicId = UUID()
		XCTAssertEqual(person.primaryPhoto(today: today, calendar: losAngeles), june14, "Without a stored primary photo, the timeline decides")
	}

	// MARK: - Helpers

	private var child: Person {
		var person = Person.createPerson()
		person.birthday = CalendarDay(year: 2020, month: 6, day: 3).startOfDay().addingTimeInterval(8 * 3600)
		return person
	}

	private func photo(_ day: CalendarDay) -> PersonPhoto {
		PersonPhoto(id: UUID(), appPicId: UUID(), precision: .day, takenDay: day, addedAt: Date(timeIntervalSince1970: 0))
	}

	private static func picture() -> UIImage {
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		return UIGraphicsImageRenderer(size: CGSize(width: 9, height: 16), format: format).image { context in
			UIColor.systemTeal.setFill()
			context.fill(CGRect(x: 0, y: 0, width: 9, height: 16))
		}
	}
}
