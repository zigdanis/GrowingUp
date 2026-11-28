import CoreData
import XCTest

@testable import Core

/// A person's photo timeline through the Core Data gateway: every photo round-trips, records follow the photos by
/// identity, and the main picture the widget shows is always the primary photo's.
final class CoreDataPhotoTimelineTests: XCTestCase {
	private let stack = InMemoryCoreDataStack()
	private lazy var gateway = CoreDataPersonsGateway(coreDataStack: stack)
	/// Midday on 2020-09-13 in every time zone the tests run in.
	private let birthday = Date(timeIntervalSince1970: 1_599_998_400)

	private func draft(
		_ precision: PhotoDatePrecision, on takenDay: CalendarDay? = nil, age: Int? = nil, added: TimeInterval
	) -> PersonPhotoDraft {
		PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(id: UUID(), crop: PhotoCrop(minX: 0.1, minY: 0, width: 0.5, height: 1)),
			originalImage: PersonImage(id: UUID(), uiImage: nil), precision: precision, takenDay: takenDay, ageYears: age,
			source: precision == .none ? .unspecified : .exif, exifDay: takenDay, addedAt: Date(timeIntervalSince1970: added))
	}

	private func parameters(photos: [PersonPhotoDraft]?, born: Date? = nil) -> AddPersonParameters {
		AddPersonParameters(
			name: "Mia", dayOfBirth: born ?? birthday, timeOfBirth: born ?? birthday, appImage: photos?.first?.appImage,
			widgetImage: PersonImage(id: UUID(), crop: .whole), isOnWidget: false, photos: photos)
	}

	private func photoRecords() throws -> Int {
		let context = stack.persistentContainer.newBackgroundContext()
		return try context.performAndWait { try context.count(for: CoreDataPersonPhoto.fetchRequest()) }
	}

	private func assertPrimary(_ person: Person, is photo: PersonPhotoDraft?, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(person.appPicId, photo?.appImage.id, "main picture", file: file, line: line)
		XCTAssertEqual(person.originalPicId, photo?.originalImage?.id, "original", file: file, line: line)
		XCTAssertEqual(person.appPicCrop, photo?.appImage.crop, "region", file: file, line: line)
	}

	func testEveryPhotoRoundTripsAndTheLatestDatedOneIsTheMainPicture() async throws {
		let baby = draft(.day, on: CalendarDay(year: 2021, month: 1, day: 5), added: 4)
		let latest = draft(.month, on: CalendarDay(year: 2024, month: 6, day: 1), added: 1)
		let atTwo = draft(.age, age: 2, added: 2)
		let screenshot = draft(.none, added: 9)
		let timeline = [screenshot, baby, latest, atTwo]
		let added = try await gateway.add(parameters: parameters(photos: timeline))

		XCTAssertEqual(added.photos, [latest, atTwo, baby, screenshot].map(\.photo), "Every photo, by when it was added")
		assertPrimary(added, is: latest)
		let fetched = try await gateway.fetchPersons()
		XCTAssertEqual(fetched, [added])
		XCTAssertEqual(try photoRecords(), 4)
		XCTAssertEqual(
			fetched.first?.timelinePhotos(today: .today()), [baby, atTwo, latest, screenshot].map(\.photo),
			"The timeline from the earliest, the undated photo last")
	}

	func testEditingTheTimelineKeepsReplacesAndRemovesPhotosByIdentity() async throws {
		let first = draft(.day, on: CalendarDay(year: 2021, month: 1, day: 5), added: 1)
		let second = draft(.year, on: CalendarDay(year: 2022, month: 1, day: 1), added: 2)
		let added = try await gateway.add(parameters: parameters(photos: [first, second]))
		assertPrimary(added, is: second)

		var redated = first
		redated.precision = .day
		redated.takenDay = CalendarDay(year: 2023, month: 3, day: 3)
		redated.source = .manual
		let newcomer = draft(.none, added: 3)
		let edited = try await gateway.edit(person: added, with: parameters(photos: [redated, newcomer]))

		XCTAssertEqual(edited.photos, [redated.photo, newcomer.photo])
		XCTAssertEqual(edited.photos.first?.exifDay, first.exifDay, "The photo's own date is kept after an edit")
		assertPrimary(edited, is: redated)
		XCTAssertEqual(try photoRecords(), 2, "The removed photo's record is gone")
		let fetched = try await gateway.fetchPersons()
		XCTAssertEqual(fetched, [edited])
	}

	func testAnEmptyTimelineLeavesNoMainPicture() async throws {
		let added = try await gateway.add(parameters: parameters(photos: [draft(.none, added: 1)]))
		var cleared = parameters(photos: [])
		cleared.appImage = PersonImage(id: UUID())
		let edited = try await gateway.edit(person: added, with: cleared)
		XCTAssertEqual(edited.photos, [])
		assertPrimary(edited, is: nil)
		XCTAssertEqual(edited.widgetPicId, cleared.widgetImage?.id, "The widget picture is the editor's own")
		XCTAssertEqual(try photoRecords(), 0)
	}

	func testABirthdayEditMovesAnAgePhotoAndTheMainPictureWithIt() async throws {
		let atOne = draft(.age, age: 1, added: 1)
		let dayPhoto = draft(.day, on: CalendarDay(year: 2021, month: 12, day: 1), added: 2)
		let added = try await gateway.add(parameters: parameters(photos: [atOne, dayPhoto]))
		assertPrimary(added, is: dayPhoto)
		// Born a year later, the photo at one moves past the other one.
		let edited = try await gateway.edit(
			person: added, with: parameters(photos: [atOne, dayPhoto], born: birthday.addingTimeInterval(365 * 86_400)))
		assertPrimary(edited, is: atOne)
	}

	func testASinglePhotoSaveReframesThePrimaryPhotoAndKeepsTheOthers() async throws {
		let older = draft(.day, on: CalendarDay(year: 2021, month: 1, day: 5), added: 1)
		let primary = draft(.day, on: CalendarDay(year: 2023, month: 1, day: 5), added: 2)
		let added = try await gateway.add(parameters: parameters(photos: [older, primary]))
		let reframed = PersonImage(id: UUID(), uiImage: nil, crop: PhotoCrop(minX: 0, minY: 0, width: 0.4, height: 0.8))
		var single = parameters(photos: nil)
		single.appImage = reframed
		single.originalImage = primary.originalImage

		let edited = try await gateway.edit(person: added, with: single)

		var expected = primary.photo
		expected.appPicId = reframed.id
		expected.appPicCrop = reframed.crop
		XCTAssertEqual(edited.photos, [older.photo, expected], "The primary photo keeps its identity and date")
		XCTAssertEqual(edited.appPicId, reframed.id)
		XCTAssertEqual(try photoRecords(), 2)
	}

	func testRemovingAPersonRemovesTheirPhotoRecords() async throws {
		let added = try await gateway.add(parameters: parameters(photos: [draft(.none, added: 1), draft(.none, added: 2)]))
		XCTAssertEqual(try photoRecords(), 2)
		try await gateway.remove(person: added)
		XCTAssertEqual(try photoRecords(), 0)
	}

	// MARK: - Upgrade

	/// A store of the previous model holding one person with a framed photo, opened with the current model.
	private func upgradedStore(
		in directory: URL, picture: UUID, original: UUID, crop: PhotoCrop, createdDate: Date
	) throws -> NSPersistentContainer {
		let storeURL = directory.appendingPathComponent("GrowingUp.sqlite")
		let previous = try PersistentStoreFile.load(model: PersistentStoreFile.model(named: "GrowingUpOriginalPhotos.mom"), storeURL: storeURL)
		try previous.viewContext.performAndWait {
			let person = CoreDataPerson(context: previous.viewContext)
			person.name = "Ada"
			person.birthdate = birthday
			person.createdDate = createdDate
			person.appPicId = picture.uuidString
			person.originalPicId = original.uuidString
			person.appPicCrop = crop.storedValue
			try previous.viewContext.save()
		}
		try PersistentStoreFile.close(previous)
		return try PersistentStoreFile.load(model: PersistentStoreFile.model(), storeURL: storeURL)
	}

	private func temporaryDirectory() throws -> URL {
		let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
		addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
		return directory
	}

	private func photoRecords(in container: NSPersistentContainer) throws -> Int {
		try container.viewContext.performAndWait { try container.viewContext.count(for: CoreDataPersonPhoto.fetchRequest()) }
	}

	/// A person framed before timelines reads with their photo as their one undated photo, and its first save writes it,
	/// identity, original and region unchanged.
	func testAnUpgradedPersonsFramedPhotoBecomesTheirOnlyPhotoAndItsFirstSaveWritesIt() async throws {
		let (picture, original) = (UUID(), UUID())
		let crop = PhotoCrop(minX: 0.25, minY: 0, width: 0.5, height: 1)
		let createdDate = Date(timeIntervalSince1970: 1_600_000_000)
		let container = try upgradedStore(in: temporaryDirectory(), picture: picture, original: original, crop: crop, createdDate: createdDate)
		defer { try? PersistentStoreFile.close(container) }
		let upgradedGateway = CoreDataPersonsGateway(
			coreDataStack: CoreDataStackImplementation(makeContainer: { container }, loadStore: { _ in }))
		let people = try await upgradedGateway.fetchPersons()
		let person = try XCTUnwrap(people.first)
		let legacy = PersonPhoto.legacy(appPicId: picture, originalPicId: original, appPicCrop: crop, addedAt: createdDate)
		XCTAssertEqual(person.photos, [legacy])
		XCTAssertEqual(person.primaryPhoto(today: .today()), legacy)
		XCTAssertEqual(try photoRecords(in: container), 0, "Nothing is written until a save")

		var renamed = AddPersonParameters(
			name: "Ada Lovelace", dayOfBirth: birthday, timeOfBirth: birthday, appImage: PersonImage(id: picture, crop: crop),
			widgetImage: nil, isOnWidget: false, originalImage: PersonImage(id: original))
		let saved = try await upgradedGateway.edit(person: person, with: renamed)
		XCTAssertEqual(saved.photos, [legacy], "Saving writes the same photo, date and all")
		XCTAssertEqual(try photoRecords(in: container), 1)

		renamed.appImage = nil
		renamed.originalImage = nil
		let withoutPhoto = try await upgradedGateway.edit(person: saved, with: renamed)
		XCTAssertEqual(withoutPhoto.photos, [])
		XCTAssertNil(withoutPhoto.appPicId)
		XCTAssertNil(withoutPhoto.originalPicId)
		XCTAssertEqual(try photoRecords(in: container), 0)
	}

	func testATimelineBeyondTheLimitIsRefusedAndAPhotoListedTwiceIsKeptOnce() async throws {
		let tooMany = (0...Constants.photosPerPersonLimit).map { draft(.none, added: TimeInterval($0)) }
		do {
			_ = try await gateway.add(parameters: parameters(photos: tooMany))
			XCTFail("A 25th photo is refused")
		} catch {
			XCTAssertEqual(error as? CoreError, .photosLimitReached)
		}
		XCTAssertEqual(try photoRecords(), 0)
		let nobody = try await gateway.fetchPersons()
		XCTAssertTrue(nobody.isEmpty, "Nobody is added")

		let first = draft(.day, on: CalendarDay(year: 2021, month: 1, day: 5), added: 1)
		var twin = draft(.year, on: CalendarDay(year: 2022, month: 1, day: 1), added: 2)
		twin.id = first.id
		let full = [first, twin] + (1..<Constants.photosPerPersonLimit).map { draft(.none, added: TimeInterval(10 + $0)) }
		let added = try await gateway.add(parameters: parameters(photos: full))
		XCTAssertEqual(added.photos.count, Constants.photosPerPersonLimit, "Twenty-four photos, the twin not counted")
		XCTAssertEqual(added.photos.first { $0.id == first.id }, first.photo, "The first photo of an identity is kept")
		XCTAssertEqual(try photoRecords(), Constants.photosPerPersonLimit)

		do {
			_ = try await gateway.edit(person: added, with: parameters(photos: tooMany))
			XCTFail("A 25th photo is refused")
		} catch {
			XCTAssertEqual(error as? CoreError, .photosLimitReached)
		}
		let unchanged = try await gateway.fetchPersons()
		XCTAssertEqual(unchanged, [added], "The stored timeline stays as it was")
	}
}
