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

	/// A newer photo saved on the day it was taken over an upgraded person's photo stays their photo on the days after:
	/// the save makes the legacy photo an ordinary undated one.
	func testAPhotoThatTookOverFromTheLegacyPhotoStaysPrimaryOnLaterDays() throws {
		var utc = Calendar(identifier: .gregorian)
		utc.timeZone = .gmt
		// 2026-11-28 at noon.
		let now = Date(timeIntervalSince1970: 1_795_867_200)
		let dayN = CalendarDay.today(now: now, calendar: utc)
		let legacyPicture = UUID()
		let createdDate = Date(timeIntervalSince1970: 1_600_000_000)
		let context = stack.persistentContainer.viewContext
		let personID = try context.performAndWait {
			let record = CoreDataPerson(context: context)
			record.name = "Ada"
			record.birthdate = birthday
			record.createdDate = createdDate
			record.appPicId = legacyPicture.uuidString
			try context.save()
			return try XCTUnwrap(record.id)
		}
		let legacy = PersonPhoto.legacy(appPicId: legacyPicture, originalPicId: nil, appPicCrop: nil, addedAt: createdDate)
		let fresh = PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(id: UUID(), crop: .whole), originalImage: PersonImage(id: UUID(), uiImage: nil),
			precision: .day, takenDay: dayN, source: .manual, addedAt: now)

		try context.performAndWait {
			let request = CoreDataPerson.fetchRequest()
			let record = try XCTUnwrap(context.fetch(request).first { $0.id == personID })
			XCTAssertEqual(record.person.photos, [legacy])
			// The editor gives the new photo as the main picture.
			try record.populate(with: parameters(photos: [fresh, PersonPhotoDraft(legacy)]), now: now, calendar: utc)
			try context.save()
		}

		let reloaded = try XCTUnwrap(
			try stack.persistentContainer.newBackgroundContext().performAndWait {
				try CoreDataPerson.fetchRequest().execute().first?.person
			})
		XCTAssertEqual(reloaded.appPicId, fresh.appImage.id, "The widget shows the new photo")
		XCTAssertEqual(reloaded.photos.first { $0.id == legacy.id }?.source, .unspecified, "The legacy photo is an ordinary one now")
		for later in [dayN.adding(days: 1), dayN.adding(days: 30)] {
			XCTAssertEqual(reloaded.primaryPhoto(today: later, calendar: utc)?.id, fresh.id, "Still the new photo on \(later)")
		}
	}

	func testAnAgeNoPhotoCanHaveIsRefusedBeforeAnythingChanges() async throws {
		let added = try await gateway.add(parameters: parameters(photos: [draft(.none, added: 1)]))
		for years in [PersonPhoto.maximumAgeYears + 1, -1] {
			let impossible = draft(.age, age: years, added: 2)
			do {
				_ = try await gateway.edit(person: added, with: parameters(photos: [impossible]))
				XCTFail("An age of \(years) is refused")
			} catch {
				XCTAssertEqual(error as? CoreError, .invalidPhotoDate)
			}
		}
		let unchanged = try await gateway.fetchPersons()
		XCTAssertEqual(unchanged, [added], "The stored timeline stays as it was")
		XCTAssertEqual(try photoRecords(), 1)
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

/// Days the calendar lacks, and a legacy photo once another photo took over from it.
extension CoreDataPhotoTimelineTests {
	func testADayTheCalendarLacksIsRefusedBeforeAnythingChanges() async throws {
		let february30 = CalendarDay(year: 2025, month: 2, day: 30)
		var taken = draft(.day, on: february30, added: 2)
		taken.exifDay = nil
		var recorded = draft(.day, on: CalendarDay(year: 2025, month: 2, day: 28), added: 3)
		recorded.exifDay = february30
		for impossible in [taken, recorded] {
			do {
				_ = try await gateway.add(parameters: parameters(photos: [impossible]))
				XCTFail("February 30 is refused")
			} catch {
				XCTAssertEqual(error as? CoreError, .invalidPhotoDate)
			}
		}
		let nobody = try await gateway.fetchPersons()
		XCTAssertTrue(nobody.isEmpty, "Nobody is added")
		XCTAssertEqual(try photoRecords(), 0)

		let added = try await gateway.add(parameters: parameters(photos: [draft(.none, added: 1)]))
		for impossible in [taken, recorded] {
			do {
				_ = try await gateway.edit(person: added, with: parameters(photos: [impossible]))
				XCTFail("February 30 is refused")
			} catch {
				XCTAssertEqual(error as? CoreError, .invalidPhotoDate)
			}
		}
		let unchanged = try await gateway.fetchPersons()
		XCTAssertEqual(unchanged, [added], "The stored timeline stays as it was")
		XCTAssertEqual(try photoRecords(), 1)
	}

	/// Once a newer photo has taken over from the legacy photo and been saved, removing that newer photo in a later
	/// session leaves the remaining dated photo primary: the legacy photo is an ordinary undated one by then and never
	/// reclaims its place.
	func testRemovingThePhotoThatTookOverFromTheLegacyPhotoLeavesTheDatedPhotoPrimary() throws {
		var utc = Calendar(identifier: .gregorian)
		utc.timeZone = .gmt
		// 2026-11-28 at noon.
		let now = Date(timeIntervalSince1970: 1_795_867_200)
		let dayN = CalendarDay.today(now: now, calendar: utc)
		let legacyPicture = UUID()
		let createdDate = Date(timeIntervalSince1970: 1_600_000_000)
		let context = stack.persistentContainer.viewContext
		try context.performAndWait {
			let record = CoreDataPerson(context: context)
			record.name = "Ada"
			record.birthdate = birthday
			record.createdDate = createdDate
			record.appPicId = legacyPicture.uuidString
			try context.save()
		}
		let legacy = PersonPhoto.legacy(appPicId: legacyPicture, originalPicId: nil, appPicCrop: nil, addedAt: createdDate)
		let baby = draft(.day, on: CalendarDay(year: 2021, month: 6, day: 1), added: 1_700_000_000)
		let fresh = PersonPhotoDraft(
			id: UUID(), appImage: PersonImage(id: UUID(), crop: .whole), originalImage: PersonImage(id: UUID(), uiImage: nil),
			precision: .day, takenDay: dayN, source: .manual, addedAt: now)
		let save = { (photos: [PersonPhotoDraft], now: Date) throws -> Person in
			try context.performAndWait {
				let request = CoreDataPerson.fetchRequest()
				let record = try XCTUnwrap(context.fetch(request).first)
				try record.populate(with: self.parameters(photos: photos), now: now, calendar: utc)
				try context.save()
				return record.person
			}
		}

		// The editor gives the new photo as the main picture.
		let tookOver = try save([fresh, PersonPhotoDraft(legacy), baby], now)
		XCTAssertEqual(tookOver.appPicId, fresh.appImage.id)
		XCTAssertEqual(tookOver.photos.first { $0.id == legacy.id }?.source, .unspecified)

		let later = now.addingTimeInterval(3 * 86_400)
		let remaining = try save(tookOver.photos.filter { $0.id != fresh.id }.map(PersonPhotoDraft.init), later)

		XCTAssertEqual(remaining.appPicId, baby.appImage.id, "The dated photo stands for the person, not the former legacy photo")
		XCTAssertEqual(remaining.primaryPhoto(today: CalendarDay.today(now: later, calendar: utc), calendar: utc)?.id, baby.id)
		XCTAssertEqual(remaining.photos.count, 2)
	}
}

/// A birthday left alone saves as it was, on any calendar, and one edited keeps its era and leap month.
extension CoreDataPhotoTimelineTests {
	/// March 22, 2023 is the first day of the leap second month of the Chinese calendar: saved on the Gregorian calendar,
	/// then renamed on the Chinese one without touching the birthday, it stays March 22, never the first day of the
	/// ordinary second month, February 20.
	func testARenameOnTheChineseCalendarKeepsABirthdayInALeapMonth() throws {
		var gregorian = Calendar(identifier: .gregorian)
		gregorian.timeZone = .gmt
		var chinese = Calendar(identifier: .chinese)
		chinese.timeZone = .gmt
		let born = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2023, month: 3, day: 22, hour: 12)))
		XCTAssertEqual(chinese.dateComponents([.month, .day], from: born).isLeapMonth, true)
		let now = Date(timeIntervalSince1970: 1_795_867_200)
		let context = stack.persistentContainer.viewContext
		let renamed = try context.performAndWait {
			let record = CoreDataPerson(context: context)
			try record.populate(with: parameters(photos: [], born: born), now: now, calendar: gregorian)
			var rename = parameters(photos: [], born: record.birthdate)
			rename.name = "Mila"
			try record.populate(with: rename, now: now, calendar: chinese)
			try context.save()
			return record.person
		}
		XCTAssertEqual(renamed.name, "Mila")
		XCTAssertEqual(renamed.birthday, born, "Not February 20, 2023")
	}

	/// A time picked for a birthday in a leap month of the Chinese calendar keeps that day.
	func testATimeEditedOnTheChineseCalendarKeepsALeapMonth() throws {
		var chinese = Calendar(identifier: .chinese)
		chinese.timeZone = .gmt
		var gregorian = Calendar(identifier: .gregorian)
		gregorian.timeZone = .gmt
		let day = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2023, month: 3, day: 22, hour: 12)))
		let time = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 15, minute: 30)))
		let edited = AddPersonParameters(name: "Mia", dayOfBirth: day, timeOfBirth: time, appImage: nil, widgetImage: nil, isOnWidget: false)

		XCTAssertEqual(edited.dateComponents(in: chinese).isLeapMonth, true)
		XCTAssertEqual(
			edited.combinedDate(in: chinese), gregorian.date(from: DateComponents(year: 2023, month: 3, day: 22, hour: 15, minute: 30)))
	}

	/// 1:30 comes twice in New York on November 1, 2026, when daylight saving time ends: a birthday at the second 1:30,
	/// left alone, stays at it rather than move an hour back to the first.
	func testABirthdayLeftAloneKeepsTheRepeatedHourItIsIn() throws {
		var newYork = Calendar(identifier: .gregorian)
		newYork.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
		// 06:30 UTC, 1:30 EST, an hour after 1:30 EDT.
		let born = Date(timeIntervalSince1970: 1_793_514_600)
		let unchanged = AddPersonParameters(name: "Mia", dayOfBirth: born, timeOfBirth: born, appImage: nil, widgetImage: nil, isOnWidget: false)

		XCTAssertEqual(unchanged.combinedDate(in: newYork), born)
		let subsecond = born.addingTimeInterval(0.75)
		XCTAssertEqual(
			AddPersonParameters(name: "Mia", dayOfBirth: subsecond, timeOfBirth: subsecond, appImage: nil, widgetImage: nil, isOnWidget: false)
				.combinedDate(in: newYork), born, "In whole seconds")
	}
}
