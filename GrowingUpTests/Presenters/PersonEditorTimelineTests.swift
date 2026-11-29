import Core
import CoreData
import XCTest

@testable import GrowingUp

/// The editor's photo timeline: photos added with the date they record, dated by hand, selected for framing and removed,
/// with the widget picture following whichever photo is primary.
@MainActor
final class PersonEditorTimelineTests: XCTestCase {
	/// 28 November 2026 at noon, when the session starts.
	private let now = Date(timeIntervalSince1970: 1_795_867_200)

	func testAPhotoBringsTheCaptureDayItRecords() async {
		let editor = await newPersonEditor()
		let taken = day(2020, 4, 16)
		editor.addPhoto(framed(takenOn: taken), from: .photos)
		XCTAssertEqual(editor.selectedPhoto?.precision, .day)
		XCTAssertEqual(editor.selectedPhoto?.takenDay, taken)
		XCTAssertEqual(editor.selectedPhoto?.exifDay, taken)
		XCTAssertEqual(editor.selectedPhoto?.source, .exif)
		editor.addPhoto(framed(), from: .camera)
		XCTAssertEqual(editor.selectedPhoto?.precision, PhotoDatePrecision.none, "A screenshot records no capture day")
		XCTAssertEqual(editor.photos.count, 2)
		XCTAssertEqual(editor.appImage?.id, editor.selectedPhoto?.appImage.id, "The added photo is the one framed")
	}

	func testTheLatestPhotoIsPrimaryAndTheWidgetFollowsIt() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(takenOn: day(2024, 1, 10)), from: .photos)
		let latest = try XCTUnwrap(editor.selectedPhoto)
		XCTAssertEqual(editor.primaryPhotoID, latest.id)
		XCTAssertEqual(editor.widgetPicture?.id, latest.appImage.id, "The widget shows the primary photo's picture")
		editor.addPhoto(framed(takenOn: day(2021, 6, 1)), from: .photos)
		let earlier = try XCTUnwrap(editor.selectedPhotoID)
		XCTAssertEqual(editor.primaryPhotoID, latest.id, "An earlier photo never takes the latest one's place")
		XCTAssertEqual(editor.orderedPhotos.map(\.id), [earlier, latest.id])

		editor.setPhotoDate(id: earlier, precision: .year, takenDay: day(2025, 1, 1), ageYears: nil)
		XCTAssertEqual(editor.primaryPhotoID, earlier, "Dated later by hand, it becomes the latest")
		XCTAssertEqual(editor.widgetPicture?.id, editor.primaryPhoto?.appImage.id, "and the widget picture follows it")
		XCTAssertEqual(editor.photos.first { $0.id == earlier }?.source, .manual)

		editor.addPhoto(framed(), from: .photos)
		XCTAssertEqual(editor.primaryPhotoID, editor.selectedPhotoID, "An undated photo counts from the day it was added, today")
	}

	func testSelectingAnotherPhotoKeepsEachPhotosPicturesAndIsNoChange() async {
		let person = storedPerson(photos: [
			stored(precision: .day, takenDay: day(2021, 6, 1)), stored(precision: .day, takenDay: day(2024, 1, 10))
		])
		let editor = SceneConfigurator(gateway: PersonsGatewaySpy(), now: { [now] in now }).editor(person: person, onMutation: { _ in })
		await editor.load()
		XCTAssertEqual(editor.selectedPhotoID, person.photos[1].id, "The primary photo opens first")
		editor.selectPhoto(person.photos[0].id)
		XCTAssertEqual(editor.appImage?.id, person.photos[0].appPicId)
		XCTAssertFalse(editor.isDirty, "Choosing which photo to frame changes nothing stored")
		editor.reframePhoto(id: person.photos[1].id, framed: framed())
		let reframed = editor.photos.first { $0.id == person.photos[1].id }?.appImage
		editor.selectPhoto(person.photos[1].id)
		XCTAssertEqual(editor.appImage, reframed, "The other photo's new framing was kept")
	}

	func testRemovingThePrimaryPhotoMovesTheSelectionAndTheWidget() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(takenOn: day(2021, 6, 1)), from: .photos)
		let earlier = editor.selectedPhotoID
		editor.addPhoto(framed(takenOn: day(2024, 1, 10)), from: .photos)
		let latest = try XCTUnwrap(editor.selectedPhotoID)
		editor.removePhoto(id: latest)
		XCTAssertEqual(editor.selectedPhotoID, earlier)
		XCTAssertEqual(editor.primaryPhotoID, earlier)
		XCTAssertEqual(editor.widgetPicture?.id, editor.primaryPhoto?.appImage.id)
		editor.removeMainPhoto()
		XCTAssertTrue(editor.photos.isEmpty)
		XCTAssertNil(editor.appImage)
		XCTAssertNil(editor.widgetPicture, "Without a photo, the widget picture goes too")
	}

	func testAStoredPhotoThatBecomesPrimaryGivesTheWidgetItsPortrait() async {
		let older = stored(precision: .day, takenDay: day(2021, 6, 1))
		let newer = stored(precision: .day, takenDay: day(2024, 1, 10))
		let person = storedPerson(photos: [older, newer])
		let editor = SceneConfigurator(gateway: PersonsGatewaySpy(), now: { [now] in now }).editor(person: person, onMutation: { _ in })
		await editor.load()
		XCTAssertEqual(editor.widgetPicture?.id, person.widgetPicId, "The saved circle belongs to the saved primary photo")
		editor.removePhoto(id: newer.id)
		XCTAssertEqual(editor.widgetPicture?.id, older.appPicId)
		XCTAssertNil(editor.widgetPicture?.crop)
	}

	func testSavingSendsTheWholeTimelineWithThePrimaryPhotoOnTheWidget() async throws {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		gateway.addPersonResultToBeReturned = .success(.createPerson())
		let editor = SceneConfigurator(gateway: gateway, now: { [now] in now }).editor(person: nil, onMutation: { _ in })
		await editor.load()
		editor.name = "Ada"
		editor.addPhoto(framed(takenOn: day(2024, 1, 10)), from: .photos)
		let latest = editor.selectedPhoto
		editor.addPhoto(framed(takenOn: day(2021, 6, 1)), from: .photos)
		let saved = await editor.save()
		XCTAssertTrue(saved)
		let parameters = try XCTUnwrap(gateway.addPersonParameters)
		XCTAssertEqual(parameters.photos.map(\.id), editor.photos.map(\.id))
		XCTAssertEqual(parameters.widgetImage?.id, latest?.appImage.id, "The primary photo's picture, not the one framed last")
	}

	func testAPersonHasRoomForTwentyFourPhotos() async {
		let editor = await newPersonEditor()
		for _ in 0..<Constants.photosPerPersonLimit { editor.addPhoto(framed(), from: .photos) }
		XCTAssertFalse(editor.canAddPhoto)
		editor.addPhoto(framed(), from: .photos)
		XCTAssertEqual(editor.photos.count, Constants.photosPerPersonLimit)
	}

	func testAPhotoTakenAtAnAgeMovesWithTheBirthday() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(), from: .photos)
		let id = try XCTUnwrap(editor.selectedPhotoID)
		editor.setPhotoDate(id: id, precision: .age, takenDay: nil, ageYears: 3)
		let dated = editor.photos.first { $0.id == id }
		XCTAssertEqual(dated?.precision, .age)
		XCTAssertEqual(dated?.ageYears, 3)
	}

	// MARK: - Helpers

	private func newPersonEditor() async -> PersonEditorPresenter {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		let editor = SceneConfigurator(gateway: gateway, now: { [now] in now }).editor(person: nil, onMutation: { _ in })
		await editor.load()
		editor.dayOfBirth = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		return editor
	}

	private func storedPerson(photos: [PersonPhoto]) -> Person {
		var person = Person.createPerson()
		person.birthday = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		person.photos = photos
		person.appPicId = photos.last?.appPicId
		person.originalPicId = photos.last?.originalPicId
		person.widgetPicCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		return person
	}

	private func stored(precision: PhotoDatePrecision, takenDay: CalendarDay?) -> PersonPhoto {
		PersonPhoto(id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: precision, takenDay: takenDay, addedAt: now)
	}

	private func framed(takenOn day: CalendarDay? = nil) -> FramedPhoto {
		let photo = Self.image(width: 900, height: 1200)
		return FramedPhoto(source: photo, crop: .whole, picture: photo, takenDay: day, dateSource: .exif)
	}

	private func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay {
		CalendarDay(year: year, month: month, day: day)
	}

	private static func image(width: Int, height: Int) -> UIImage {
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		let size = CGSize(width: width, height: height)
		return UIGraphicsImageRenderer(size: size, format: format).image { context in
			UIColor.orange.setFill()
			context.fill(CGRect(origin: .zero, size: size))
		}
	}
}
