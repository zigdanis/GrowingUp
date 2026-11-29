import Core
import XCTest

@testable import GrowingUp

/// The editor's photo session around its edges: a library saved before timelines keeps the photo and circle it showed,
/// a session open past midnight still dates today's photos, new originals wait on disk, and the circle never outlives
/// its photo.
@MainActor
final class PersonEditorPhotoSessionTests: XCTestCase {
	/// 28 November 2026 at noon, when the session starts.
	private let now = Date(timeIntervalSince1970: 1_795_867_200)

	// MARK: - An upgraded library

	func testAnOlderPhotoAddedAfterAnUpgradeKeepsThePhotoAndCircleShownBefore() async throws {
		let person = upgradedPerson()
		let editor = SceneConfigurator(gateway: PersonsGatewaySpy(), now: { [now] in now }).editor(person: person, onMutation: { _ in })
		await editor.load()
		let legacyID = try XCTUnwrap(editor.primaryPhotoID)
		XCTAssertEqual(editor.photos.first?.source, .legacy)

		editor.addPhoto(framed(takenOn: day(2019, 5, 1)), from: .photos)

		XCTAssertEqual(editor.primaryPhotoID, legacyID, "A baby photo added now does not replace the photo shown today")
		XCTAssertEqual(editor.widgetImage?.id, person.widgetPicId)
		XCTAssertEqual(editor.widgetImage?.crop, person.widgetPicCrop, "The circle framed by hand stays as it was")
		XCTAssertFalse(editor.widgetPictureIsDerived)
		let baby = try XCTUnwrap(editor.selectedPhoto)
		let timeline = editor.photos.map(\.photo)
		let shown = { (day: CalendarDay) in
			PersonPhoto.photo(on: day, of: timeline, birthday: editor.birthDay, today: editor.photoToday, calendar: editor.calendar)?.id
		}
		XCTAssertEqual(shown(day(2019, 6, 1)), baby.id, "Scrubbing back to 2019 shows the baby photo")
		XCTAssertEqual(shown(editor.photoToday), legacyID)
	}

	func testAPhotoTakenTodayAfterAnUpgradeBecomesTheLatest() async throws {
		let person = upgradedPerson()
		let editor = SceneConfigurator(gateway: PersonsGatewaySpy(), now: { [now] in now }).editor(person: person, onMutation: { _ in })
		await editor.load()
		let photo = Self.image(width: 900, height: 1200)

		editor.addPhoto(FramedPhoto(source: photo, crop: .whole, picture: photo, takenDay: editor.photoToday, dateSource: .manual), from: .camera)

		let taken = try XCTUnwrap(editor.selectedPhoto)
		XCTAssertEqual(taken.precision, .day)
		XCTAssertEqual(taken.source, .manual, "A photo just taken is dated today by hand")
		XCTAssertNil(taken.exifDay, "and records no capture day to restore")
		XCTAssertEqual(editor.primaryPhotoID, taken.id)
		XCTAssertNotEqual(editor.widgetImage?.id, person.widgetPicId, "The widget follows the new photo")
		XCTAssertTrue(editor.widgetPictureIsDerived)
	}

	// MARK: - Midnight and memory

	func testACameraPhotoTakenAfterMidnightIsNotFromTheFuture() async throws {
		var clock = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 23, minute: 50))!
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		let editor = SceneConfigurator(gateway: gateway, now: { clock }).editor(person: nil, onMutation: { _ in })
		await editor.load()
		// Edit mode stayed open past midnight.
		clock = clock.addingTimeInterval(20 * 60)
		let photo = Self.image(width: 900, height: 1200)
		let afterMidnight = day(2026, 11, 29)

		editor.addPhoto(FramedPhoto(source: photo, crop: .whole, picture: photo, takenDay: afterMidnight, dateSource: .manual), from: .camera)

		XCTAssertEqual(editor.photoToday, afterMidnight)
		XCTAssertEqual(editor.selectedPhoto?.precision, .day)
		XCTAssertEqual(editor.selectedPhoto?.takenDay, afterMidnight)
	}

	func testANewOriginalWaitsOnDiskOnceAnotherPhotoIsFramed() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(takenOn: day(2021, 6, 1)), from: .photos)
		let first = try XCTUnwrap(editor.selectedPhotoID)
		let staged = try await stagedURL(of: first, in: editor)
		XCTAssertTrue(FileManager.default.fileExists(atPath: staged.path))
		XCTAssertNotNil(editor.originalImage?.uiImage, "The photo being framed keeps its pixels")

		editor.addPhoto(framed(takenOn: day(2022, 6, 1)), from: .photos)

		let waiting = try XCTUnwrap(editor.photos.first { $0.id == first }?.originalImage)
		XCTAssertNil(waiting.uiImage, "A photo not being framed holds no decoded original")
		XCTAssertEqual(waiting.stagedOriginalURL, staged)
		editor.selectPhoto(first)
		let reloaded = await editor.loadFramingSource()
		XCTAssertEqual(reloaded.map { CropGeometry.pixelSize(of: $0) }, CGSize(width: 900, height: 1200), "Framed again from its file")
	}

	func testTheStagedFolderGoesWithItsSession() async throws {
		var store: StagedOriginalStore? = StagedOriginalStore()
		let url = try await XCTUnwrap(store).stage(Self.image(width: 30, height: 40), id: UUID())
		let directory = try XCTUnwrap(store).directory
		XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
		store = nil
		XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path), "Cancel or a finished session leaves nothing behind")
	}

	func testARemovedPhotosCircleGoesWhenTheNextOneCannotLoad() async {
		let older = stored(precision: .day, takenDay: day(2021, 6, 1))
		let newer = stored(precision: .day, takenDay: day(2024, 1, 10))
		let person = storedPerson(photos: [older, newer])
		let configurator = SceneConfigurator(
			gateway: PersonsGatewaySpy(), loadOriginal: { _ in throw CoreError.missingValue }, now: { [now] in now })
		let editor = configurator.editor(person: person, onMutation: { _ in })
		await editor.load()
		editor.removePhoto(id: newer.id)
		XCTAssertEqual(editor.widgetImage?.id, person.widgetPicId, "Until the next photo loads")

		await editor.deriveWidgetPictureForPrimaryIfNeeded()

		XCTAssertNil(editor.widgetImage, "The widget never keeps the circle of a removed photo")
		XCTAssertFalse(editor.widgetPictureIsDerived)
	}

	func testANewPrimaryPhotoWhosePicturesCannotLoadLeavesTheWidgetWithoutAPictureRatherThanAnothers() async throws {
		let older = stored(precision: .day, takenDay: day(2021, 6, 1))
		let newer = stored(precision: .day, takenDay: day(2024, 1, 10))
		let person = storedPerson(photos: [older, newer])
		let configurator = SceneConfigurator(
			gateway: PersonsGatewaySpy(), loadImage: { _ in throw CoreError.missingValue }, loadOriginal: { _ in throw CoreError.missingValue },
			now: { [now] in now })
		let editor = configurator.editor(person: person, onMutation: { _ in })
		await editor.load()
		editor.updatePhotoDate(id: newer.id, precision: .year, takenDay: day(2019, 1, 1), ageYears: nil, source: .manual)
		XCTAssertEqual(editor.primaryPhotoID, older.id)

		await editor.deriveWidgetPictureForPrimaryIfNeeded()

		XCTAssertNil(editor.widgetImage, "The circle of the photo before never stands beside the new primary photo")
		XCTAssertFalse(editor.widgetPictureIsDerived)
	}

	func testANewPrimaryPhotoWhoseOriginalCannotLoadGivesTheWidgetItsPortrait() async throws {
		let older = stored(precision: .day, takenDay: day(2021, 6, 1))
		let newer = stored(precision: .day, takenDay: day(2024, 1, 10))
		let person = storedPerson(photos: [older, newer])
		var pictures: [UUID] = []
		let configurator = SceneConfigurator(
			gateway: PersonsGatewaySpy(),
			loadImage: { image in
				pictures.append(image.id)
				return Self.image(width: 600, height: 800)
			}, loadOriginal: { _ in throw CoreError.missingValue }, now: { [now] in now })
		let editor = configurator.editor(person: person, onMutation: { _ in })
		await editor.load()
		editor.updatePhotoDate(id: newer.id, precision: .year, takenDay: day(2019, 1, 1), ageYears: nil, source: .manual)

		await editor.deriveWidgetPictureForPrimaryIfNeeded()

		XCTAssertEqual(pictures, [older.appPicId], "The new primary photo's own portrait")
		let widget = try XCTUnwrap(editor.widgetImage)
		XCTAssertNotEqual(widget.id, person.widgetPicId)
		XCTAssertTrue(editor.widgetPictureIsDerived)
		let picture = try XCTUnwrap(widget.uiImage)
		XCTAssertEqual(picture.size.width, picture.size.height, accuracy: 0.5, "The centred square of the whole portrait")
		XCTAssertNil(
			widget.crop,
			"Cut from the portrait, the circle has no region of the photo's original, which a portrait's coordinates would misplace")
	}

	// MARK: - A saved circle

	func testAPhotoThatBecomesPrimaryAgainGetsItsOwnCircleBack() async throws {
		// A circle saved earlier.
		let older = stored(precision: .day, takenDay: day(2021, 6, 1))
		let newer = stored(precision: .day, takenDay: day(2024, 1, 10))
		let person = storedPerson(photos: [older, newer])
		let configurator = SceneConfigurator(
			gateway: PersonsGatewaySpy(), loadOriginal: { _ in Self.image(width: 900, height: 1200) }, now: { [now] in now })
		let editor = configurator.editor(person: person, onMutation: { _ in })
		await editor.load()
		editor.updatePhotoDate(id: older.id, precision: .day, takenDay: day(2025, 1, 1), ageYears: nil, source: .manual)
		await editor.deriveWidgetPictureForPrimaryIfNeeded()
		XCTAssertNotEqual(editor.widgetImage?.id, person.widgetPicId, "The circle followed the other photo")

		editor.updatePhotoDate(id: older.id, precision: .day, takenDay: day(2020, 1, 1), ageYears: nil, source: .manual)

		XCTAssertEqual(editor.primaryPhotoID, newer.id)
		XCTAssertEqual(editor.widgetImage?.id, person.widgetPicId, "The saved circle is back")
		XCTAssertEqual(editor.widgetImage?.crop, person.widgetPicCrop)
		XCTAssertFalse(editor.widgetPictureIsDerived)

		// A circle framed by hand in this session.
		let fresh = await newPersonEditor()
		fresh.addPhoto(framed(takenOn: day(2024, 1, 10)), from: .photos)
		let first = try XCTUnwrap(fresh.selectedPhotoID)
		let square = Self.image(width: 300, height: 300)
		fresh.setWidgetPhoto(FramedPhoto(source: square, crop: PhotoCrop(minX: 0.1, minY: 0.2, width: 0.5, height: 0.375), picture: square))
		let custom = try XCTUnwrap(fresh.widgetImage)
		fresh.addPhoto(framed(takenOn: day(2025, 1, 10)), from: .photos)
		let second = try XCTUnwrap(fresh.selectedPhotoID)
		XCTAssertNotEqual(fresh.widgetImage?.id, custom.id)

		fresh.removePhoto(id: second)

		XCTAssertEqual(fresh.primaryPhotoID, first)
		XCTAssertEqual(fresh.widgetImage, custom, "The circle framed by hand is back, not a new centred one")
		XCTAssertFalse(fresh.widgetPictureIsDerived)
	}

	func testTodayMovesOnWhileTheSessionStaysOpen() async {
		var clock = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 23, minute: 50))!
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		let editor = SceneConfigurator(gateway: gateway, now: { clock }).editor(person: nil, onMutation: { _ in })
		await editor.load()
		XCTAssertEqual(editor.observedToday, day(2026, 11, 28))
		clock = clock.addingTimeInterval(20 * 60)

		editor.refreshToday()

		XCTAssertEqual(editor.observedToday, day(2026, 11, 29), "Whatever shows today redraws at midnight")
		XCTAssertEqual(editor.photoToday, day(2026, 11, 29))
	}

	// MARK: - Helpers

	/// A person saved before photos had a timeline: one picture and a circle framed from it by hand.
	private func upgradedPerson() -> Person {
		var person = Person.createPerson()
		person.birthday = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		person.createdDate = Date(timeIntervalSince1970: 1_600_000_000)
		person.widgetPicCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		person.photos = []
		return person
	}

	/// The staged file of the original of the photo with `id`, once its write lands.
	private func stagedURL(of id: UUID, in editor: PersonEditorPresenter) async throws -> URL {
		for _ in 0..<500 {
			if let url = editor.photos.first(where: { $0.id == id })?.originalImage?.stagedOriginalURL { return url }
			try await Task.sleep(for: .milliseconds(10))
		}
		throw CoreError.missingValue
	}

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

/// A saved circle where the photos rank differently from where the person was saved.
extension PersonEditorPhotoSessionTests {
	/// The person was saved with `framedFrom` primary, though `latest` ranks later here and now, as after a flight across
	/// time zones: the saved photo and its circle stay until a date changes, which hands the place to `latest` with a circle
	/// of its own; dated later still, the saved photo gets its circle back.
	func testTheSavedPhotoKeepsItsPlaceAndCircleUntilADateChanges() async throws {
		let framedFrom = stored(precision: .day, takenDay: day(2021, 6, 1))
		let latest = stored(precision: .day, takenDay: day(2024, 1, 10))
		var person = storedPerson(photos: [framedFrom, latest])
		person.appPicId = framedFrom.appPicId
		person.originalPicId = framedFrom.originalPicId
		var originals: [UUID] = []
		let configurator = SceneConfigurator(
			gateway: PersonsGatewaySpy(),
			loadOriginal: { image in
				originals.append(image.id)
				return Self.image(width: 900, height: 1200)
			}, now: { [now] in now })
		let editor = configurator.editor(person: person, onMutation: { _ in })
		await editor.load()
		await editor.deriveWidgetPictureForPrimaryIfNeeded()

		XCTAssertEqual(editor.primaryPhotoID, framedFrom.id, "The photo the person was saved with")
		XCTAssertEqual(editor.selectedPhotoID, framedFrom.id)
		XCTAssertEqual(editor.widgetImage?.id, person.widgetPicId)
		XCTAssertTrue(originals.isEmpty, "No new circle")
		XCTAssertFalse(editor.isDirty)

		editor.updatePhotoDate(id: latest.id, precision: .day, takenDay: day(2024, 1, 11), ageYears: nil, source: .manual)
		await editor.deriveWidgetPictureForPrimaryIfNeeded()

		XCTAssertEqual(editor.primaryPhotoID, latest.id, "A date changed: the latest photo stands for the person")
		XCTAssertEqual(originals, [try XCTUnwrap(latest.originalPicId)], "Derived from the primary photo's original")
		XCTAssertNotEqual(editor.widgetImage?.id, person.widgetPicId)
		XCTAssertTrue(editor.widgetPictureIsDerived)
		XCTAssertEqual(editor.timeline.widgetPhotoID, latest.id)

		editor.updatePhotoDate(id: framedFrom.id, precision: .day, takenDay: day(2025, 1, 1), ageYears: nil, source: .manual)

		XCTAssertEqual(editor.primaryPhotoID, framedFrom.id)
		XCTAssertEqual(editor.widgetImage?.id, person.widgetPicId, "The saved circle comes back with its own photo")
		XCTAssertEqual(editor.widgetImage?.crop, person.widgetPicCrop)
		XCTAssertFalse(editor.widgetPictureIsDerived)
	}
}
