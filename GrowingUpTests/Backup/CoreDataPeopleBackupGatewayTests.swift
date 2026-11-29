import XCTest

@testable import Core

final class CoreDataPeopleBackupGatewayTests: XCTestCase {
	private var source: BackupLibraryFixture!
	private var target: BackupLibraryFixture!

	override func setUpWithError() throws {
		source = try BackupLibraryFixture()
		target = try BackupLibraryFixture()
	}

	override func tearDownWithError() throws {
		try source.remove()
		try target.remove()
	}

	func testSnapshotHoldsEveryPersonInMosaicOrderWithEachPhotoFileOnce() async throws {
		let picture = UUID()
		let original = UUID()
		let second = try source.addPerson(name: "Leo", order: 2)
		let first = try source.addPerson(
			name: "Mia", order: 1, onWidget: true, appPic: picture, originalPic: original,
			files: ["\(picture.uuidString).png": "picture", "\(original.uuidString).heic": "original", "unrelated.txt": "x"])
		let snapshot = try await source.gateway.snapshot(createdAt: Date(), appVersion: "3.2 (50)", deviceModel: "iPhone")
		XCTAssertEqual(snapshot.document.people.map(\.id), [first, second])
		XCTAssertEqual(snapshot.document.people.first?.isOnWidget, true)
		XCTAssertEqual(
			Set(snapshot.document.photos.map(\.name)), ["\(picture.uuidString).png", "\(original.uuidString).heic"],
			"A picture in two roles is one file; files nobody refers to stay out")
		for photo in snapshot.document.photos {
			XCTAssertTrue(BackupCodec.isPhotoFile(photo.file))
			XCTAssertEqual(try ArchivedFile.digest(of: XCTUnwrap(snapshot.photoSources[photo.file])), BackupCodec.digest(inPhotoFile: photo.file))
		}
	}

	func testAPictureWhoseFileIsGoneIsLeftOutRatherThanNamedMissing() async throws {
		let picture = UUID()
		let original = UUID()
		try source.addPerson(name: "Mia", appPic: picture, originalPic: original, files: ["\(picture.uuidString).png": "picture"])
		let snapshot = try await source.gateway.snapshot(createdAt: Date(), appVersion: "1", deviceModel: "iPhone")
		let person = try XCTUnwrap(snapshot.document.people.first)
		XCTAssertEqual(person.appPicId, picture)
		XCTAssertNil(person.originalPicId)
		XCTAssertNil(person.appPicCrop, "A framing of the missing original goes with it")
		XCTAssertNoThrow(try source.roundTrip(snapshot), "The backup names no photo it lacks")
	}

	func testRestoreIntoAnEmptyLibraryAddsEveryoneWithTheirPhotosUnderNewNames() async throws {
		let picture = UUID()
		let original = UUID()
		let mia = try source.addPerson(
			name: "Mia", order: 1, onWidget: true, appPic: picture, originalPic: original,
			files: ["\(picture.uuidString).png": "picture", "\(original.uuidString).heic": "original"])
		let leo = try source.addPerson(name: "Leo", order: 2)
		let backup = try source.roundTrip(try await source.gateway.snapshot(createdAt: Date(), appVersion: "1", deviceModel: "iPhone"))

		let summary = try await target.gateway.restore(backup)

		XCTAssertEqual(summary, RestoreSummary(peopleAdded: 2, peopleAlreadyPresent: 0, peopleOverLimit: 0, intoEmptyLibrary: true))
		let people = try target.storedPeople()
		XCTAssertEqual(people.map(\.id), [mia, leo], "Identifiers and order come back")
		let restored = try XCTUnwrap(people.first)
		XCTAssertTrue(restored.isOnWidget)
		XCTAssertEqual(restored.appPicCrop, PhotoCrop(minX: 0.1, minY: 0.2, width: 0.5, height: 0.6))
		let newPicture = try XCTUnwrap(restored.appPicId)
		XCTAssertNotEqual(newPicture, picture, "Photos take new names, so no file of the library is ever replaced")
		XCTAssertEqual(restored.widgetPicId, newPicture, "A picture shared by two roles stays shared")
		XCTAssertEqual(try target.contents(of: "\(newPicture.uuidString).png"), "picture")
		XCTAssertEqual(try target.contents(of: "\(try XCTUnwrap(restored.originalPicId).uuidString).heic"), "original")
		XCTAssertEqual(try target.photoFiles().count, 2)
	}

	func testRestoreOnlyAddsWhoIsMissingAndNeverChangesAnyone() async throws {
		let mia = try step("add Mia") { try source.addPerson(name: "Mia", order: 1) }
		try step("add Leo") { try source.addPerson(name: "Leo", birthday: Date(timeIntervalSince1970: 1_500_033_600), order: 2) }
		try step("add Ava") { try source.addPerson(name: "Ava", order: 3) }
		let snapshot = try await source.gateway.snapshot(createdAt: Date(), appVersion: "1", deviceModel: "iPhone")
		let backup = try step("round trip") { try source.roundTrip(snapshot) }
		// Mia is here by identifier, renamed since; Leo was added again by hand after a reinstall. Both of Leo's birthdays
		// fall at midday UTC, on the same day in every time zone.
		try step("add Mia Rose") { try target.addPerson(name: "Mia Rose", order: 1, id: mia) }
		try step("add leo") { try target.addPerson(name: "  leo ", birthday: Date(timeIntervalSince1970: 1_500_033_600 + 3600), order: 2) }

		let summary = try await target.gateway.restore(backup)

		XCTAssertEqual(summary, RestoreSummary(peopleAdded: 1, peopleAlreadyPresent: 2, peopleOverLimit: 0, intoEmptyLibrary: false))
		XCTAssertEqual(try target.storedPeople().map(\.name), ["Mia Rose", "  leo ", "Ava"], "Nobody here changes; Ava joins the end")
		let again = try await target.gateway.restore(backup)
		XCTAssertEqual(again.peopleAdded, 0, "Restoring the same backup again adds nobody")
	}

	@discardableResult
	private func step<T>(_ name: String, _ body: () throws -> T) throws -> T {
		do {
			return try body()
		} catch {
			XCTFail("\(name): \(error)")
			throw error
		}
	}

	func testRestoreStopsAtThePeopleAndWidgetLimits() async throws {
		for index in 0..<8 {
			try source.addPerson(name: "Person \(index)", order: Int64(index), onWidget: index < Constants.widgetPeopleLimit)
		}
		let backup = try source.roundTrip(try await source.gateway.snapshot(createdAt: Date(), appVersion: "1", deviceModel: "iPhone"))
		for index in 0..<(Constants.peopleLimit - 5) {
			try target.addPerson(name: "Here \(index)", order: Int64(index), onWidget: index < 2)
		}

		let summary = try await target.gateway.restore(backup)

		XCTAssertEqual(summary.peopleAdded, 5)
		XCTAssertEqual(summary.peopleOverLimit, 3)
		let people = try target.storedPeople()
		XCTAssertEqual(people.count, Constants.peopleLimit)
		XCTAssertEqual(people.filter(\.isOnWidget).count, Constants.widgetPeopleLimit, "Only as many pins as the widget holds")
		XCTAssertEqual(people.suffix(5).map(\.name), (0..<5).map { "Person \($0)" }, "The first of the backup fit, in its order")
	}

	func testTwoPeopleOfOneBackupWithTheSameNameAndBirthdayAreBothRestored() async throws {
		try source.addPerson(name: "Sam", order: 1)
		try source.addPerson(name: "Sam", order: 2)
		let backup = try source.roundTrip(try await source.gateway.snapshot(createdAt: Date(), appVersion: "1", deviceModel: "iPhone"))
		let summary = try await target.gateway.restore(backup)
		XCTAssertEqual(summary.peopleAdded, 2)
	}

	func testAnOrdinaryAddAfterARestoreFilledTheLastPlaceIsRefused() async throws {
		for index in 0..<(Constants.peopleLimit - 1) {
			try target.addPerson(name: "Here \(index)", order: Int64(index))
		}
		try source.addPerson(name: "Mia")
		let backup = try source.roundTrip(try await source.gateway.snapshot(createdAt: Date(), appVersion: "1", deviceModel: "iPhone"))
		_ = try await target.gateway.restore(backup)

		let persons = CoreDataPersonsGateway(coreDataStack: target.stack)
		do {
			_ = try await persons.add(parameters: AddPersonParameters.createParameters())
			XCTFail("The library is full")
		} catch {
			XCTAssertEqual(error as? CoreError, .peopleLimitReached)
		}
		XCTAssertEqual(try target.storedPeople().count, Constants.peopleLimit)
	}

	func testARestoreThatFailsAddsNobodyAndLeavesNoFileBehind() async throws {
		let first = UUID()
		let second = UUID()
		try source.addPerson(name: "Mia", order: 1, appPic: first, files: ["\(first.uuidString).png": "one"])
		try source.addPerson(name: "Leo", order: 2, appPic: second, files: ["\(second.uuidString).png": "two"])
		let backup = try source.roundTrip(try await source.gateway.snapshot(createdAt: Date(), appVersion: "1", deviceModel: "iPhone"))
		// Leo's photo can't be read: Mia's, already written, must go again.
		let missing = try XCTUnwrap(backup.document.photos.first { $0.name.hasPrefix(second.uuidString) })
		var files = backup.photoFiles
		files[missing.file] = nil
		let existing = UUID()
		try target.addPerson(name: "Ava", appPic: existing, files: ["\(existing.uuidString).png": "kept"])

		do {
			_ = try await target.gateway.restore(LoadedBackup(document: backup.document, photoFiles: files))
			XCTFail("A photo that can't be read fails the restore")
		} catch {
			XCTAssertEqual(error as? BackupError, .photoUnavailable)
		}
		XCTAssertEqual(try target.storedPeople().map(\.name), ["Ava"])
		XCTAssertEqual(try target.photoFiles(), ["\(existing.uuidString).png"])
	}
}

/// Every photo of a person's timeline goes into a backup and comes back from it, under new names.
extension CoreDataPeopleBackupGatewayTests {
	func testATimelineComesBackWithEveryPhotoUnderNewNames() async throws {
		let shared = UUID()
		let baby = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: shared, appPicCrop: PhotoCrop(minX: 0, minY: 0, width: 0.5, height: 1), precision: .day,
			takenDay: CalendarDay(year: 2021, month: 2, day: 3), source: .exif, exifDay: CalendarDay(year: 2021, month: 2, day: 3),
			addedAt: Date(timeIntervalSince1970: 1_650_000_000))
		let toddler = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: shared, precision: .age, ageYears: 2, source: .manual,
			addedAt: Date(timeIntervalSince1970: 1_660_000_000))
		let undated = PersonPhoto(id: UUID(), appPicId: UUID(), addedAt: Date(timeIntervalSince1970: 1_670_000_000))
		let pictures = [baby.appPicId, toddler.appPicId, undated.appPicId]
		var files = Dictionary(uniqueKeysWithValues: pictures.map { ("\($0.uuidString).png", "picture \($0.uuidString)") })
		files["\(shared.uuidString).heic"] = "original"
		let mia = try source.addPerson(
			name: "Mia", appPic: toddler.appPicId, originalPic: shared, files: files)
		try source.addPhotos([baby, toddler, undated], toPerson: mia)
		let snapshot = try await source.gateway.snapshot(createdAt: Date(), appVersion: "4.0", deviceModel: "iPhone")
		XCTAssertEqual(snapshot.document.photos.count, 4, "Each picture once, the shared original too")
		let backup = try source.roundTrip(snapshot)

		_ = try await target.gateway.restore(backup)

		let restored = try XCTUnwrap(try target.storedPeople().first)
		XCTAssertEqual(restored.photos.count, 3)
		let byDate = Dictionary(uniqueKeysWithValues: restored.photos.map { ($0.addedAt, $0) })
		for original in [baby, toddler, undated] {
			let photo = try XCTUnwrap(byDate[original.addedAt])
			XCTAssertEqual(photo.id, original.id)
			XCTAssertNotEqual(photo.appPicId, original.appPicId, "Pictures take new names")
			XCTAssertEqual(try target.contents(of: "\(photo.appPicId.uuidString).png"), "picture \(original.appPicId.uuidString)")
			XCTAssertEqual(photo.precision, original.precision)
			XCTAssertEqual(photo.takenDay, original.takenDay)
			XCTAssertEqual(photo.ageYears, original.ageYears)
			XCTAssertEqual(photo.source, original.source)
			XCTAssertEqual(photo.exifDay, original.exifDay)
			XCTAssertEqual(photo.appPicCrop, original.appPicCrop)
		}
		let originals = Set(restored.photos.compactMap(\.originalPicId))
		XCTAssertEqual(originals.count, 1, "An original two photos share stays shared")
		XCTAssertEqual(originals.first, restored.originalPicId)
		XCTAssertEqual(try target.contents(of: "\(try XCTUnwrap(originals.first).uuidString).heic"), "original")
		XCTAssertEqual(restored.appPicId, byDate[toddler.addedAt]?.appPicId)
		XCTAssertEqual(try target.photoFiles().count, 4)
	}

	func testAVersion1BackupRestoresTheOnePictureAsAnUndatedPhoto() async throws {
		let picture = UUID()
		try source.addPerson(name: "Mia", appPic: picture, files: ["\(picture.uuidString).png": "picture"])
		let backup = try source.roundTrip(try await source.gateway.snapshot(createdAt: Date(), appVersion: "3.2", deviceModel: "iPhone"))
		var document = backup.document
		document.formatVersion = 1
		document.people = document.people.map { person in
			var person = person
			person.photos = nil
			return person
		}

		_ = try await target.gateway.restore(LoadedBackup(document: document, photoFiles: backup.photoFiles))

		let restored = try XCTUnwrap(try target.storedPeople().first)
		let newPicture = try XCTUnwrap(restored.appPicId)
		XCTAssertEqual(
			restored.photos,
			[PersonPhoto.legacy(appPicId: newPicture, originalPicId: nil, appPicCrop: nil, addedAt: restored.createdDate)])
		XCTAssertEqual(try target.contents(of: "\(newPicture.uuidString).png"), "picture")
	}

	func testAPrimaryPhotoWhoseFileIsGoneGivesWayToTheNextInTheAppAndTheWidget() async throws {
		let latest = PersonPhoto(
			id: UUID(), appPicId: UUID(), precision: .day, takenDay: CalendarDay(year: 2024, month: 6, day: 1), source: .manual,
			addedAt: Date(timeIntervalSince1970: 1_650_000_000))
		let earlier = PersonPhoto(
			id: UUID(), appPicId: UUID(), precision: .day, takenDay: CalendarDay(year: 2022, month: 6, day: 1), source: .manual,
			addedAt: Date(timeIntervalSince1970: 1_660_000_000))
		let widget = UUID()
		let mia = try source.addPerson(
			name: "Mia", appPic: latest.appPicId, widgetPic: widget,
			files: ["\(earlier.appPicId.uuidString).png": "earlier", "\(widget.uuidString).png": "circle of the latest"])
		try source.addPhotos([latest, earlier], toPerson: mia)

		let snapshot = try await source.gateway.snapshot(createdAt: Date(), appVersion: "4.0", deviceModel: "iPhone")

		let backedUp = try XCTUnwrap(snapshot.document.people.first)
		XCTAssertEqual(backedUp.photos?.map(\.id), [earlier.id])
		XCTAssertEqual(backedUp.appPicId, earlier.appPicId)
		XCTAssertEqual(backedUp.widgetPicId, earlier.appPicId, "The widget never shows the circle of a photo that is gone")
		XCTAssertEqual(snapshot.document.photos.map(\.name), ["\(earlier.appPicId.uuidString).png"], "Nobody refers to the old circle")

		_ = try await target.gateway.restore(try source.roundTrip(snapshot))

		let restored = try XCTUnwrap(try target.storedPeople().first)
		let primary = try XCTUnwrap(restored.primaryPhoto(today: .today()))
		XCTAssertEqual(primary.id, earlier.id)
		XCTAssertEqual(restored.appPicId, primary.appPicId)
		XCTAssertEqual(restored.widgetPicId, primary.appPicId)
		XCTAssertNil(restored.widgetPicCrop)
		XCTAssertEqual(try target.contents(of: "\(primary.appPicId.uuidString).png"), "earlier")
		XCTAssertEqual(try target.photoFiles().count, 1)
	}

	func testARestoredMainPictureOutsideTheTimelineGivesWayToItsPrimaryPhoto() async throws {
		let kept = PersonPhoto(
			id: UUID(), appPicId: UUID(), precision: .year, takenDay: CalendarDay(year: 2022, month: 1, day: 1), source: .manual,
			addedAt: Date(timeIntervalSince1970: 1_650_000_000))
		let stray = UUID()
		let mia = try source.addPerson(
			name: "Mia", appPic: stray, files: ["\(kept.appPicId.uuidString).png": "kept", "\(stray.uuidString).png": "stray"])
		try source.addPhotos([kept], toPerson: mia)
		let backup = try source.roundTrip(try await source.gateway.snapshot(createdAt: Date(), appVersion: "4.0", deviceModel: "iPhone"))
		// As a hand-edited backup could say: a main picture that is no photo of the timeline.
		var document = backup.document
		document.people[0].appPicId = stray
		document.people[0].widgetPicId = stray

		_ = try await target.gateway.restore(LoadedBackup(document: document, photoFiles: backup.photoFiles))

		let restored = try XCTUnwrap(try target.storedPeople().first)
		XCTAssertEqual(restored.photos.map(\.id), [kept.id])
		XCTAssertEqual(restored.appPicId, restored.photos.first?.appPicId)
		XCTAssertEqual(restored.widgetPicId, restored.appPicId)
		XCTAssertEqual(try target.photoFiles().count, 1, "The stray picture is not written")
	}

	func testARestoreOfAnImpossibleTimelineLeavesTheLibraryUntouched() async throws {
		let existing = UUID()
		try target.addPerson(name: "Ava", appPic: existing, files: ["\(existing.uuidString).png": "kept"])
		let picture = UUID()
		let mia = try source.addPerson(name: "Mia", appPic: picture, files: ["\(picture.uuidString).png": "picture"])
		try source.addPhotos(
			[PersonPhoto(id: UUID(), appPicId: picture, precision: .age, ageYears: 3, source: .manual, addedAt: Date())], toPerson: mia)
		let backup = try source.roundTrip(try await source.gateway.snapshot(createdAt: Date(), appVersion: "4.0", deviceModel: "iPhone"))
		let photo = try XCTUnwrap(backup.document.people.first?.photos?.first)
		var tooMany = backup.document.people[0]
		tooMany.photos = (0...Constants.photosPerPersonLimit).map { _ in
			var copy = photo
			copy.id = UUID()
			return copy
		}
		for age in [Int.max, PersonPhoto.maximumAgeYears + 1, -1] {
			var ancient = backup.document.people[0]
			ancient.photos?[0].ageYears = age
			for person in [ancient, tooMany] {
				var document = backup.document
				document.people = [person]
				do {
					// Straight to the gateway, as a backup that never went through `BackupCodec` would come.
					_ = try await target.gateway.restore(LoadedBackup(document: document, photoFiles: backup.photoFiles))
					XCTFail("Age \(age), \(person.photos?.count ?? 0) photos")
				} catch {
					XCTAssertEqual(error as? BackupError, .notABackup)
				}
				XCTAssertEqual(try target.storedPeople().map(\.name), ["Ava"])
				XCTAssertEqual(try target.photoFiles(), ["\(existing.uuidString).png"])
			}
		}
	}

	func testARestoreKeepsEachPhotoOnce() async throws {
		let picture = UUID()
		let mia = try source.addPerson(name: "Mia", appPic: picture, files: ["\(picture.uuidString).png": "picture"])
		try source.addPhotos([PersonPhoto(id: UUID(), appPicId: picture, addedAt: Date())], toPerson: mia)
		let backup = try source.roundTrip(try await source.gateway.snapshot(createdAt: Date(), appVersion: "4.0", deviceModel: "iPhone"))
		let photo = try XCTUnwrap(backup.document.people.first?.photos?.first)
		var document = backup.document
		document.people[0].photos = [photo, photo]

		_ = try await target.gateway.restore(LoadedBackup(document: document, photoFiles: backup.photoFiles))

		XCTAssertEqual(try target.storedPeople().first?.photos.map(\.id), [photo.id])
		XCTAssertEqual(try target.photoFiles().count, 1)
	}

	/// People match by name and the Gregorian day of birth, whatever calendar the device uses: June 1 of Heisei 2, 1990,
	/// and of Reiwa 2, 2020, share a year, a month and a day on the Japanese calendar, yet stay two birthdays.
	func testPeopleMatchByTheGregorianDayOfBirthOnAnyCalendar() throws {
		var japanese = Calendar(identifier: .japanese)
		japanese.timeZone = .current
		let heisei2 = try XCTUnwrap(japanese.date(from: DateComponents(era: 235, year: 2, month: 6, day: 1, hour: 12)))
		let reiwa2 = try XCTUnwrap(japanese.date(from: DateComponents(era: 236, year: 2, month: 6, day: 1, hour: 12)))
		XCTAssertEqual(
			japanese.dateComponents([.year, .month, .day], from: heisei2), japanese.dateComponents([.year, .month, .day], from: reiwa2))

		XCTAssertEqual(CoreDataPeopleBackupGateway.matchKey(name: " Mia ", birthday: heisei2), "mia|1990-06-01")
		XCTAssertEqual(CoreDataPeopleBackupGateway.matchKey(name: "Mia", birthday: reiwa2), "mia|2020-06-01")
	}
}
