import XCTest

@testable import Core
@testable import GrowingUp

/// Limits, duplicates and other people's pictures: nothing is written past the limit, a photo counts once, and only a
/// picture nobody in the library refers to any more is removed, whatever the caller last saw.
final class CachePersonsGatewayLibraryTests: XCTestCase {
	private var sut: CachePersonsGateway!
	private let coreDataGatewaySpy = PersonsGatewaySpy()
	private let imageStoreSpy = ImageStoreSpy()

	override func setUp() {
		sut = CachePersonsGateway(coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy)
	}

	private func parameters(appImage: PersonImage?, widgetImage: PersonImage?) -> AddPersonParameters {
		AddPersonParameters(name: "John", dayOfBirth: Date(), timeOfBirth: Date(), appImage: appImage, widgetImage: widgetImage, isOnWidget: false)
	}

	private func person(appPicID: UUID?, widgetPicID: UUID?) -> Person {
		Person(id: UUID(), name: "John", birthday: Date(), appPicId: appPicID, widgetPicId: widgetPicID, isOnWidget: false, createdDate: Date())
	}

	/// `person` as the store returns them once their main, widget and original pictures are these.
	private func edited(_ person: Person, app: UUID?, widget: UUID?? = nil, original: UUID?? = nil) -> Person {
		var edited = person
		edited.appPicId = app
		if let widget { edited.widgetPicId = widget }
		if let original { edited.originalPicId = original }
		edited.photos = []
		return edited
	}

	private func newDraft() -> PersonPhotoDraft {
		PersonPhotoDraft(id: UUID(), appImage: PersonImage(uiImage: UIImage()), originalImage: PersonImage(uiImage: UIImage()), addedAt: Date())
	}

	func testATimelineBeyondTheLimitIsRefusedBeforeAnyFileIsWritten() async throws {
		var parameters = parameters(appImage: nil, widgetImage: nil)
		parameters.photos = (0...Constants.photosPerPersonLimit).map { _ in newDraft() }
		do {
			_ = try await sut.add(parameters: parameters)
			XCTFail("A 25th photo is refused")
		} catch {
			XCTAssertEqual(error as? CoreError, .photosLimitReached)
		}
		let person = person(appPicID: UUID(), widgetPicID: nil)
		coreDataGatewaySpy.library = [person]
		do {
			_ = try await sut.edit(person: person, with: parameters)
			XCTFail("A 25th photo is refused")
		} catch {
			XCTAssertEqual(error as? CoreError, .photosLimitReached)
		}
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty)
		XCTAssertTrue(imageStoreSpy.savedOriginals.isEmpty)
		XCTAssertFalse(coreDataGatewaySpy.addPersonCalled)
		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled)
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty)
	}

	func testAPhotoListedTwiceStoresOnlyTheFilesItKeeps() async throws {
		let first = newDraft()
		var twin = newDraft()
		twin.id = first.id
		var parameters = parameters(appImage: nil, widgetImage: nil)
		parameters.photos = [first, twin] + (1..<Constants.photosPerPersonLimit).map { _ in newDraft() }
		coreDataGatewaySpy.addPersonResultToBeReturned = .success(Person.createPerson())

		_ = try await sut.add(parameters: parameters)

		let stored = Set(imageStoreSpy.savedImages.map(\.id) + imageStoreSpy.savedOriginals.map(\.id))
		XCTAssertTrue(stored.contains(first.appImage.id))
		XCTAssertFalse(stored.contains(twin.appImage.id), "The store keeps the first photo of an identity, so only its files are written")
		XCTAssertFalse(stored.contains(try XCTUnwrap(twin.originalImage).id))
		XCTAssertEqual(stored.count, 2 * Constants.photosPerPersonLimit, "Twenty-four photos, the twin not counted")
	}

	func testAPictureAnotherPersonSharesStaysWhenOneIsRemovedOrEdited() async throws {
		let shared = UUID()
		let mia = person(appPicID: UUID(), widgetPicID: shared)
		let leo = person(appPicID: shared, widgetPicID: nil)
		coreDataGatewaySpy.library = [mia, leo]
		coreDataGatewaySpy.removePersonResultToBeReturned = .success(())

		try await sut.remove(person: mia)

		XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [mia.appPicId], "Leo still shows the shared picture")

		imageStoreSpy.deletedImages = []
		let replacement = PersonImage(uiImage: UIImage())
		coreDataGatewaySpy.library = [mia, leo]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(edited(mia, app: replacement.id, widget: .some(nil)))
		_ = try await sut.edit(person: mia, with: parameters(appImage: replacement, widgetImage: nil))
		XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [mia.appPicId])
	}

	// MARK: - An editor opened before another edit landed

	/// The person an editor opened on, with one photo, and the person once another editor's save replaced that photo with
	/// a newer one and a new circle, removing the first photo's files.
	private func staleAndSaved() -> (stale: Person, saved: Person) {
		let first = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, addedAt: Date(timeIntervalSince1970: 1_700_000_000))
		var stale = person(appPicID: first.appPicId, widgetPicID: UUID())
		stale.originalPicId = first.originalPicId
		stale.appPicCrop = first.appPicCrop
		stale.widgetPicCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		stale.photos = [first]
		let newer = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: PhotoCrop(minX: 0.1, minY: 0, width: 0.8, height: 1),
			precision: .day, takenDay: CalendarDay(year: 2026, month: 5, day: 1), source: .manual,
			addedAt: Date(timeIntervalSince1970: 1_700_000_100))
		var saved = stale
		saved.photos = [newer]
		saved.appPicId = newer.appPicId
		saved.originalPicId = newer.originalPicId
		saved.appPicCrop = newer.appPicCrop
		saved.widgetPicId = UUID()
		saved.widgetPicCrop = PhotoCrop(minX: 0.3, minY: 0.2, width: 0.4, height: 0.3)
		return (stale, saved)
	}

	/// What the stale editor saves: its timeline and circle as it opened them, with `photos` in place of the timeline.
	private func staleEdit(of stale: Person, photos: [PersonPhotoDraft]? = nil) -> AddPersonParameters {
		var parameters = parameters(
			appImage: stale.appPicId.map { PersonImage(id: $0, uiImage: nil, crop: stale.appPicCrop) },
			widgetImage: stale.widgetPicId.map { PersonImage(id: $0, uiImage: nil, crop: stale.widgetPicCrop) })
		parameters.originalImage = stale.originalPicId.map { PersonImage(id: $0, uiImage: nil) }
		parameters.photos = photos ?? stale.photos.map(PersonPhotoDraft.init)
		return parameters
	}

	func testANameEditFromAStaleEditorKeepsThePhotosAnotherEditSavedMeanwhile() async throws {
		let (stale, saved) = staleAndSaved()
		coreDataGatewaySpy.library = [saved]
		var renamed = saved
		renamed.name = "Johnny"
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(renamed)
		var parameters = staleEdit(of: stale)
		parameters.name = "Johnny"

		_ = try await sut.edit(person: stale, with: parameters)

		let written = try XCTUnwrap(coreDataGatewaySpy.addPersonParameters)
		XCTAssertEqual(written.name, "Johnny", "The new name is saved")
		XCTAssertEqual(written.photos?.map(\.photo), saved.photos, "The photos the other edit saved stay, not the ones the editor opened on")
		XCTAssertEqual(written.appImage?.id, saved.appPicId)
		XCTAssertEqual(written.appImage?.crop, saved.appPicCrop)
		XCTAssertEqual(written.originalImage?.id, saved.originalPicId)
		XCTAssertEqual(written.widgetImage?.id, saved.widgetPicId, "The newer circle stays")
		XCTAssertEqual(written.widgetImage?.crop, saved.widgetPicCrop)
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty && imageStoreSpy.savedOriginals.isEmpty, "Nothing is written")
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty, "None of the newer photo's files is removed")
	}

	func testAPhotoEditFromAStaleEditorIsRefusedBeforeAnyFileIsWrittenOrRemoved() async throws {
		let (stale, saved) = staleAndSaved()
		let added = newDraft()
		var reframed = PersonPhotoDraft(stale.photos[0])
		reframed.appImage = PersonImage(uiImage: UIImage(), crop: PhotoCrop(minX: 0, minY: 0, width: 0.5, height: 0.5))
		var recircled = staleEdit(of: stale)
		recircled.widgetImage = PersonImage(uiImage: UIImage(), crop: .whole)
		let edits: [(String, AddPersonParameters)] = [
			("a photo added", staleEdit(of: stale, photos: stale.photos.map(PersonPhotoDraft.init) + [added])),
			("the photo removed", staleEdit(of: stale, photos: [])),
			("the photo framed anew", staleEdit(of: stale, photos: [reframed])),
			("the circle framed anew", recircled)
		]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(saved)
		for (change, parameters) in edits {
			coreDataGatewaySpy.library = [saved]

			do {
				_ = try await sut.edit(person: stale, with: parameters)
				XCTFail("An edit with \(change) is refused")
			} catch {
				XCTAssertEqual(error as? CoreError, .personChanged, change)
			}

			XCTAssertEqual(coreDataGatewaySpy.library, [saved], "The other edit's photos stay as they are: \(change)")
		}
		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled, "Nothing changes in the store")
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty && imageStoreSpy.savedOriginals.isEmpty, "Nothing is written")
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty, "Nothing is removed")
	}

	func testASinglePhotoEditFromAStaleEditorIsRefusedToo() async throws {
		let (stale, saved) = staleAndSaved()
		coreDataGatewaySpy.library = [saved]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(saved)
		var parameters = staleEdit(of: stale)
		parameters.photos = nil
		parameters.appImage = PersonImage(uiImage: UIImage())

		do {
			_ = try await sut.edit(person: stale, with: parameters)
			XCTFail("A new photo over a stale one is refused")
		} catch {
			XCTAssertEqual(error as? CoreError, .personChanged)
		}
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty)
		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled)

		var renamed = saved
		renamed.name = "Johnny"
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(renamed)
		parameters = staleEdit(of: stale)
		parameters.photos = nil
		parameters.name = "Johnny"
		_ = try await sut.edit(person: stale, with: parameters)
		XCTAssertEqual(coreDataGatewaySpy.addPersonParameters.photos?.map(\.photo), saved.photos, "A rename alone keeps the newer photos")
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty)
	}

	func testARollbackNeverRemovesAPictureThatWasAlreadyStored() async throws {
		let person = person(appPicID: UUID(), widgetPicID: nil)
		coreDataGatewaySpy.library = [person]
		coreDataGatewaySpy.editPersonResultToBeReturned = .failure(.coreDataSaveFailed)
		let alreadyStored = PersonImage(uiImage: UIImage())
		imageStoreSpy.existingIDs = [alreadyStored.id]
		let fresh = PersonImage(uiImage: UIImage())

		do {
			_ = try await sut.edit(person: person, with: parameters(appImage: alreadyStored, widgetImage: fresh))
			XCTFail("Expected Core Data failure")
		} catch {
			XCTAssertEqual(imageStoreSpy.savedImages.map(\.id), [fresh.id], "A stored picture is never written again")
			XCTAssertEqual(imageStoreSpy.deletedImages.map(\.id), [fresh.id], "Only what this save wrote goes")
		}
	}

	func testChangesRunOneAtATime() async throws {
		let mia = person(appPicID: UUID(), widgetPicID: nil)
		let leo = person(appPicID: UUID(), widgetPicID: nil)
		coreDataGatewaySpy.library = [mia, leo]
		coreDataGatewaySpy.removePersonResultToBeReturned = .success(())
		let replacement = PersonImage(uiImage: UIImage())
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(edited(mia, app: replacement.id))
		var events = [String]()
		coreDataGatewaySpy.onFetch = {
			events.append("read")
			// A suspension in the middle of a change, where another one would slip in if they were not serialized.
			await Task.yield()
		}
		coreDataGatewaySpy.onEdit = { events.append("edit") }
		coreDataGatewaySpy.onRemove = { events.append("remove") }
		imageStoreSpy.onSave = { events.append("save") }
		imageStoreSpy.onDelete = { events.append("delete") }

		async let editing: Person = sut.edit(person: mia, with: parameters(appImage: replacement, widgetImage: nil))
		async let removing: Void = sut.remove(person: leo)
		_ = try await (editing, removing)

		let edit = ["read", "save", "edit", "read", "delete"]
		let removal = ["read", "remove", "read", "delete"]
		XCTAssertTrue(events == edit + removal || events == removal + edit, "\(events)")
	}

	func testAStagedOriginalIsStoredFromItsFile() async throws {
		let staged = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).heic")
		try Data("encoded original".utf8).write(to: staged)
		defer { try? FileManager.default.removeItem(at: staged) }
		let original = PersonImage(id: UUID(), uiImage: nil, stagedOriginalURL: staged)
		var parameters = parameters(appImage: PersonImage(uiImage: UIImage()), widgetImage: nil)
		parameters.originalImage = original
		coreDataGatewaySpy.addPersonResultToBeReturned = .success(Person.createPerson())

		_ = try await sut.add(parameters: parameters)

		XCTAssertEqual(imageStoreSpy.savedOriginals.map(\.id), [original.id], "An original held only in its staged file is new too")
		let store = MemoryImageStore()
		try await store.saveOriginal(original)
		XCTAssertEqual(store.files["\(original.id.uuidString).heic"], Data("encoded original".utf8), "Copied as it is, never decoded")
	}
}

/// A birthday from an editor opened before another edit landed, which would hand the primary photo to another photo.
extension CachePersonsGatewayLibraryTests {
	/// Born January 2020, with a photo taken in June 2023. One editor adds a photo dated at four, which, from January
	/// 2024, stands for the person; another, opened before that, moves the birthday to January 2019 and leaves the photos
	/// alone. Four then falls in January 2023, which would hand the main picture back to the June photo while the widget
	/// kept the age photo's picture, so the edit is refused before anything is written.
	func testABirthdayFromAStaleEditorThatWouldMoveThePrimaryPhotoIsRefused() async throws {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		let noon = { (year: Int, month: Int, day: Int) in calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))! }
		sut = CachePersonsGateway(
			coreDataGateway: coreDataGatewaySpy, imageStore: imageStoreSpy, calendar: calendar, now: { noon(2026, 11, 28) })
		let june = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day,
			takenDay: CalendarDay(year: 2023, month: 6, day: 10), source: .exif, addedAt: noon(2024, 1, 1))
		var stale = Person(
			id: UUID(), name: "John", birthday: noon(2020, 1, 15), appPicId: june.appPicId, widgetPicId: june.appPicId, isOnWidget: true,
			createdDate: noon(2024, 1, 1), originalPicId: june.originalPicId, appPicCrop: june.appPicCrop, photos: [june])
		stale.widgetPicCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		let atFour = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .age, ageYears: 4, source: .manual,
			addedAt: noon(2025, 2, 1))
		var saved = stale
		saved.photos = [june, atFour]
		saved.appPicId = atFour.appPicId
		saved.originalPicId = atFour.originalPicId
		saved.widgetPicId = atFour.appPicId
		saved.widgetPicCrop = nil
		XCTAssertEqual(saved.primaryPhoto(today: CalendarDay(year: 2026, month: 11, day: 28), calendar: calendar), atFour)
		coreDataGatewaySpy.library = [saved]
		coreDataGatewaySpy.editPersonResultToBeReturned = .success(saved)
		var parameters = staleEdit(of: stale)
		parameters.dayOfBirth = noon(2019, 1, 15)
		parameters.timeOfBirth = noon(2019, 1, 15)

		do {
			_ = try await sut.edit(person: stale, with: parameters)
			XCTFail("A birthday that hands the newer photos' primary to another photo is refused")
		} catch {
			XCTAssertEqual(error as? CoreError, .personChanged)
		}

		XCTAssertFalse(coreDataGatewaySpy.editPersonCalled, "Nothing changes in the store")
		XCTAssertEqual(coreDataGatewaySpy.library, [saved])
		XCTAssertTrue(imageStoreSpy.savedImages.isEmpty && imageStoreSpy.savedOriginals.isEmpty, "Nothing is written")
		XCTAssertTrue(imageStoreSpy.deletedImages.isEmpty, "Nothing is removed")

		parameters.dayOfBirth = noon(2020, 2, 15)
		parameters.timeOfBirth = noon(2020, 2, 15)
		_ = try await sut.edit(person: stale, with: parameters)
		let written = try XCTUnwrap(coreDataGatewaySpy.addPersonParameters)
		XCTAssertEqual(written.photos?.map(\.photo), saved.photos, "A birthday that keeps the primary photo saves over the newer photos")
		XCTAssertEqual(written.widgetImage?.id, saved.widgetPicId)
	}
}
