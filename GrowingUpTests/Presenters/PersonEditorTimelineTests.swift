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

	func testAPhotoBringsTheCaptureDayItRecordsUnlessThatIsInTheFuture() async {
		let editor = await newPersonEditor()
		let taken = day(2020, 4, 16)
		editor.addPhoto(framed(takenOn: taken), from: .photos)
		XCTAssertEqual(editor.selectedPhoto?.precision, .day)
		XCTAssertEqual(editor.selectedPhoto?.takenDay, taken)
		XCTAssertEqual(editor.selectedPhoto?.exifDay, taken)
		XCTAssertEqual(editor.selectedPhoto?.source, .exif)
		editor.addPhoto(framed(), from: .camera)
		XCTAssertEqual(editor.selectedPhoto?.precision, PhotoDatePrecision.none, "A screenshot records no capture day")
		editor.addPhoto(framed(takenOn: day(2027, 1, 1)), from: .photos)
		XCTAssertEqual(editor.selectedPhoto?.precision, PhotoDatePrecision.none, "A clock set wrong cannot date a photo in the future")
		XCTAssertNil(editor.selectedPhoto?.exifDay)
		XCTAssertEqual(editor.photos.count, 3)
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

		editor.updatePhotoDate(id: earlier, precision: .year, takenDay: day(2025, 1, 1), ageYears: nil, source: .manual)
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
		let reframed = PersonImage(uiImage: UIImage(), crop: PhotoCrop(minX: 0, minY: 0, width: 0.5, height: 1))
		editor.appImage = reframed
		editor.selectPhoto(person.photos[0].id)
		XCTAssertEqual(editor.appImage?.id, person.photos[0].appPicId)
		editor.selectPhoto(person.photos[1].id)
		XCTAssertEqual(editor.appImage, reframed, "The other photo's new framing was kept")
		editor.appImage = PersonImage(id: person.photos[1].appPicId, crop: .whole)
		editor.selectPhoto(person.photos[0].id)
		XCTAssertFalse(editor.isDirty, "Choosing which photo to frame changes nothing stored")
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

	func testSavingSendsTheWholeTimelineWithThePrimaryPhotosPictures() async throws {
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
		XCTAssertEqual(parameters.photos?.count, 2)
		XCTAssertEqual(parameters.appImage?.id, latest?.appImage.id, "The main picture is the primary photo's, not the one framed last")
		XCTAssertEqual(parameters.originalImage?.id, latest?.originalImage?.id)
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
		editor.updatePhotoDate(id: id, precision: .age, takenDay: day(2020, 1, 1), ageYears: 3, source: .manual)
		let dated = editor.photos.first { $0.id == id }
		XCTAssertEqual(dated?.precision, .age)
		XCTAssertNil(dated?.takenDay, "An age keeps no day, so an edited birthday moves it")
		XCTAssertEqual(dated?.ageYears, 3)
	}

	func testAnAgeIsKeptWithinTheAgesThePersonHasReached() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(), from: .photos)
		let id = try XCTUnwrap(editor.selectedPhotoID)
		XCTAssertEqual(editor.maximumPhotoAge, 8, "Born in March 2018")
		editor.updatePhotoDate(id: id, precision: .age, takenDay: nil, ageYears: 250, source: .manual)
		XCTAssertEqual(editor.selectedPhoto?.ageYears, 8, "No age the person has not reached")
		editor.updatePhotoDate(id: id, precision: .age, takenDay: nil, ageYears: -3, source: .manual)
		XCTAssertEqual(editor.selectedPhoto?.ageYears, 0)
		editor.updatePhotoDate(id: id, precision: .age, takenDay: nil, ageYears: nil, source: .manual)
		XCTAssertEqual(editor.selectedPhoto?.ageYears, 0, "An age without years changes nothing")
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
