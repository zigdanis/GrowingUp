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
		let before = MosaicPicturesRequest(persons: persons, referenceDay: nil, today: today)
		let after = MosaicPicturesRequest(persons: persons, referenceDay: nil, today: CalendarDay(year: 2026, month: 11, day: 29))
		XCTAssertNotEqual(before, after, "A new today reloads the tiles, whose primary photo may change with it")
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
