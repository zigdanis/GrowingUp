import XCTest

@testable import Core

final class BackupCodecTests: XCTestCase {
	private let digest = String(repeating: "ab", count: 32)

	private func document(photos: [BackupPhoto] = [], formatVersion: Int = BackupDocument.currentFormatVersion) -> BackupDocument {
		var person = BackupPerson(
			Person(
				id: UUID(), name: "Mia", birthday: Date(timeIntervalSince1970: 1_600_000_000.5), appPicId: nil, widgetPicId: nil,
				isOnWidget: true, createdDate: Date(timeIntervalSince1970: 1_700_000_000.125), celebratesBirthdays: false, displayOrder: 3))
		person.appPicCrop = PhotoCrop(minX: 0.1, minY: 0.2, width: 0.3, height: 0.4)
		var document = BackupDocument(createdAt: Date(), appVersion: "3.2 (50)", deviceModel: "iPhone", people: [person], photos: photos)
		document.formatVersion = formatVersion
		return document
	}

	func testADocumentReadsBackAsItWasWrittenToTheMillisecond() throws {
		let photo = BackupPhoto(name: "\(UUID().uuidString).heic", file: "\(digest).heic", size: 12)
		let written = document(photos: [photo])
		let read = try BackupCodec.decode(BackupCodec.encode(written))
		XCTAssertEqual(read.people, written.people)
		XCTAssertEqual(read.photos, [photo])
		XCTAssertEqual(read.createdAt.timeIntervalSince1970, written.createdAt.timeIntervalSince1970, accuracy: 0.001)
	}

	func testANewerFormatAsksForAnUpdate() throws {
		let data = try BackupCodec.encode(document(formatVersion: BackupDocument.currentFormatVersion + 1))
		XCTAssertThrowsError(try BackupCodec.decode(data)) { XCTAssertEqual($0 as? BackupError, .newerVersion) }
	}

	func testAnythingElseIsNotABackup() throws {
		let unsafe = [
			BackupPhoto(name: "../\(UUID().uuidString).png", file: "\(digest).png", size: 1),
			BackupPhoto(name: "\(UUID().uuidString).png", file: "../\(digest).png", size: 1),
			BackupPhoto(name: "\(UUID().uuidString).png", file: "\(digest).heic", size: 1),
			BackupPhoto(name: "notes.txt", file: "\(digest).png", size: 1)
		]
		for photo in unsafe {
			XCTAssertThrowsError(try BackupCodec.decode(BackupCodec.encode(document(photos: [photo]))), photo.name) {
				XCTAssertEqual($0 as? BackupError, .notABackup)
			}
		}
		let manifest = Data(#"{"format": "growingup-preserved-store", "formatVersion": 1}"#.utf8)
		for data in [Data("not json".utf8), manifest, Data(#"{"format": "growingup-backup", "formatVersion": 1}"#.utf8)] {
			XCTAssertThrowsError(try BackupCodec.decode(data)) { XCTAssertEqual($0 as? BackupError, .notABackup) }
		}
	}

	func testAPictureWithoutItsFileIsNotABackup() throws {
		var written = document()
		written.people[0].appPicId = UUID()
		XCTAssertThrowsError(try BackupCodec.decode(BackupCodec.encode(written))) { XCTAssertEqual($0 as? BackupError, .notABackup) }
	}

	func testPhotoFilesAreNamedByTheirDigestWithTheirOwnExtension() {
		XCTAssertEqual(BackupCodec.photoFile(digest: digest, name: "\(UUID().uuidString).HEIC"), "\(digest).heic")
		XCTAssertTrue(BackupCodec.isPhotoFile("\(digest).jpg"))
		XCTAssertFalse(BackupCodec.isPhotoFile("\(digest.uppercased()).png"))
		XCTAssertFalse(BackupCodec.isPhotoFile("\(digest).gif"))
		XCTAssertFalse(BackupCodec.isPhotoFile("photos/\(digest).png"))
	}
}

/// Version 2 keeps each person's photo timeline; a version 1 backup, written before timelines, still reads.
extension BackupCodecTests {
	private func timelinePhoto(
		_ precision: PhotoDatePrecision, on takenDay: CalendarDay? = nil, age: Int? = nil, original: Bool = true
	) -> PersonPhoto {
		PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: original ? UUID() : nil,
			appPicCrop: original ? PhotoCrop(minX: 0.25, minY: 0, width: 0.5, height: 1) : nil, precision: precision, takenDay: takenDay,
			ageYears: age, source: precision == .none ? .unspecified : .manual, exifDay: CalendarDay(year: 2023, month: 4, day: 5),
			addedAt: Date(timeIntervalSince1970: 1_700_000_000.25))
	}

	/// A backup of one person with `timeline`, its primary photo their main picture, and a file for every picture.
	private func timelineDocument(_ timeline: [PersonPhoto]) -> BackupDocument {
		let primary = timeline.last
		let person = Person(
			id: UUID(), name: "Mia", birthday: Date(timeIntervalSince1970: 1_600_000_000), appPicId: primary?.appPicId, widgetPicId: nil,
			isOnWidget: false, createdDate: Date(timeIntervalSince1970: 1_650_000_000), originalPicId: primary?.originalPicId,
			appPicCrop: primary?.appPicCrop, photos: timeline)
		let backupPerson = BackupPerson(person)
		let files = backupPerson.pictureIds.map { BackupPhoto(name: "\($0.uuidString).png", file: "\(digest).png", size: 1) }
		return BackupDocument(createdAt: Date(), appVersion: "4.0 (60)", deviceModel: "iPhone", people: [backupPerson], photos: files)
	}

	/// `document` as JSON, changed by `change` before it is read.
	private func decode(_ document: BackupDocument, changing change: (inout [String: Any]) -> Void) throws -> BackupDocument {
		var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: BackupCodec.encode(document)) as? [String: Any])
		change(&json)
		return try BackupCodec.decode(JSONSerialization.data(withJSONObject: json))
	}

	func testATimelineReadsBackAsItWasWritten() throws {
		let timeline = [
			timelinePhoto(.day, on: CalendarDay(year: 2023, month: 4, day: 5)), timelinePhoto(.month, on: CalendarDay(year: 2022, month: 7, day: 1)),
			timelinePhoto(.year, on: CalendarDay(year: 2021, month: 1, day: 1)), timelinePhoto(.age, age: 3), timelinePhoto(.none, original: false)
		]
		let written = timelineDocument(timeline)
		XCTAssertEqual(written.formatVersion, 2)
		let read = try BackupCodec.decode(BackupCodec.encode(written))
		XCTAssertEqual(read.people, written.people)
		XCTAssertEqual(read.people.first?.photos?.count, 5)
		XCTAssertEqual(Set(read.people.first?.pictureIds ?? []).count, 9, "Every picture and original of the timeline")
		let json = try XCTUnwrap(String(bytes: BackupCodec.encode(written), encoding: .utf8))
		XCTAssertTrue(json.contains(#""takenDay" : "2023-04-05""#), "Days are written as yyyy-MM-dd")
	}

	func testAVersion1BackupWithoutTimelinesStillReads() throws {
		let read = try decode(timelineDocument([timelinePhoto(.none)])) { json in
			json["formatVersion"] = 1
			json["people"] = (json["people"] as? [[String: Any]])?.map { $0.filter { $0.key != "photos" } }
		}
		XCTAssertEqual(read.formatVersion, 1)
		XCTAssertNil(read.people.first?.photos)
		XCTAssertNotNil(read.people.first?.appPicId)
	}

	func testATimelineNoVersionCouldHaveSavedIsNotABackup() throws {
		let dated = timelinePhoto(.day, on: CalendarDay(year: 2023, month: 4, day: 5))
		var undatedDay = dated
		undatedDay.takenDay = nil
		var negativeAge = timelinePhoto(.age, age: 1)
		negativeAge.ageYears = -1
		let overflowingAge = timelinePhoto(.age, age: Int.max)
		let impossibleAge = timelinePhoto(.age, age: PersonPhoto.maximumAgeYears + 1)
		let missingAge = timelinePhoto(.age)
		var datedNone = timelinePhoto(.none)
		datedNone.takenDay = CalendarDay(year: 2023, month: 1, day: 1)
		var emptyCrop = dated
		emptyCrop.id = UUID()
		emptyCrop.appPicCrop = PhotoCrop(minX: 0, minY: 0, width: 0, height: 1)
		let tooMany = (0...Constants.photosPerPersonLimit).map { _ in timelinePhoto(.none, original: false) }
		XCTAssertNoThrow(try BackupCodec.decode(BackupCodec.encode(timelineDocument([timelinePhoto(.age, age: PersonPhoto.maximumAgeYears)]))))
		let impossible = [[dated, dated], [undatedDay], [negativeAge], [overflowingAge], [impossibleAge], [missingAge], [datedNone], [emptyCrop], tooMany]
		for timeline in impossible {
			XCTAssertThrowsError(try BackupCodec.decode(BackupCodec.encode(timelineDocument(timeline)))) {
				XCTAssertEqual($0 as? BackupError, .notABackup)
			}
		}
		var missingFile = timelineDocument([dated])
		missingFile.photos.removeAll { $0.name.hasPrefix(dated.appPicId.uuidString) }
		XCTAssertThrowsError(try BackupCodec.decode(BackupCodec.encode(missingFile))) { XCTAssertEqual($0 as? BackupError, .notABackup) }
		for (key, value) in [("takenDay", "2023-02-30"), ("precision", "week"), ("source", "guess")] {
			XCTAssertThrowsError(
				try decode(timelineDocument([dated])) { json in
					var people = json["people"] as? [[String: Any]] ?? []
					var photos = people[0]["photos"] as? [[String: Any]] ?? []
					photos[0][key] = value
					people[0]["photos"] = photos
					json["people"] = people
				}, key
			) { XCTAssertEqual($0 as? BackupError, .notABackup) }
		}
	}

	func testATimelineWithADayTheCalendarLacksIsNotABackup() throws {
		let february30 = CalendarDay(year: 2025, month: 2, day: 30)
		var taken = timelinePhoto(.day, on: february30)
		taken.exifDay = nil
		var recorded = timelinePhoto(.day, on: CalendarDay(year: 2025, month: 2, day: 28))
		recorded.exifDay = february30
		for photo in [taken, recorded] {
			XCTAssertFalse(BackupPersonPhoto(photo).hasConsistentDate)
			XCTAssertThrowsError(try BackupCodec.decode(BackupCodec.encode(timelineDocument([photo])))) {
				XCTAssertEqual($0 as? BackupError, .notABackup)
			}
		}
		XCTAssertThrowsError(
			try decode(timelineDocument([timelinePhoto(.day, on: CalendarDay(year: 2025, month: 2, day: 28))])) { json in
				var people = json["people"] as? [[String: Any]] ?? []
				var photos = people[0]["photos"] as? [[String: Any]] ?? []
				photos[0]["exifDay"] = "2025-02-30"
				people[0]["photos"] = photos
				json["people"] = people
			}
		) { XCTAssertEqual($0 as? BackupError, .notABackup) }
	}

	// MARK: - Pictures kept

	func testAWidgetPictureThatOutlivedEveryPortraitStays() throws {
		let widget = UUID()
		let crop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		let portrait = PersonPhoto(
			id: UUID(), appPicId: UUID(), precision: .day, takenDay: CalendarDay(year: 2024, month: 1, day: 10), source: .manual,
			addedAt: Date(timeIntervalSince1970: 1))
		let person = BackupPerson(
			Person(
				id: UUID(), name: "Mia", birthday: Date(timeIntervalSince1970: 1_600_000_000), appPicId: portrait.appPicId,
				widgetPicId: widget, isOnWidget: true, createdDate: Date(timeIntervalSince1970: 1_600_000_000), widgetPicCrop: crop,
				photos: [portrait]))

		let kept = person.keepingPictures([widget], today: CalendarDay(year: 2026, month: 11, day: 28))

		XCTAssertEqual(kept.photos, [])
		XCTAssertNil(kept.appPicId)
		XCTAssertEqual(kept.widgetPicId, widget, "The widget picture alone still shows the person")
		XCTAssertEqual(kept.widgetPicCrop, crop)
	}

	func testALegacyPhotoTakenOverBeforeTheBackupStaysUndatedOnceRestored() throws {
		let today = CalendarDay(year: 2026, month: 11, day: 28)
		let createdDate = Date(timeIntervalSince1970: 1_600_000_000)
		let legacy = PersonPhoto.legacy(appPicId: UUID(), originalPicId: nil, appPicCrop: nil, addedAt: createdDate)
		let fresh = PersonPhoto(
			id: UUID(), appPicId: UUID(), precision: .day, takenDay: today, source: .manual, addedAt: Date(timeIntervalSince1970: 1_795_867_200))
		let person = BackupPerson(
			Person(
				id: UUID(), name: "Mia", birthday: createdDate, appPicId: fresh.appPicId, widgetPicId: nil, isOnWidget: false,
				createdDate: createdDate, photos: [legacy, fresh]))

		let restored = try person.restorable(today: today)

		XCTAssertEqual(restored.photos?.first { $0.id == legacy.id }?.source, .unspecified)
		XCTAssertEqual(restored.appPicId, fresh.appPicId)
		let photos = try XCTUnwrap(restored.photos).map(\.photo)
		let birthDay = CalendarDay(date: createdDate)
		XCTAssertEqual(PersonPhoto.primary(of: photos, birthday: birthDay, today: today.adding(days: 1))?.id, fresh.id)
	}

	/// Saved on March 11, when the legacy photo still counted as taken that day and stood for the person over one taken
	/// on March 10, and restored where it is still March 10: the legacy photo the backup's main picture is stays primary,
	/// with the circle framed from it, so the app and the widget show the same photo as before the backup.
	func testALegacyPhotoTheBackupStoodForStaysPrimaryWhereverTheRestoreRuns() throws {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		let march10 = CalendarDay(year: 2026, month: 3, day: 10)
		let createdDate = Date(timeIntervalSince1970: 1_600_000_000)
		let legacy = PersonPhoto.legacy(appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, addedAt: createdDate)
		let taken = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: PhotoCrop(minX: 0.1, minY: 0, width: 0.8, height: 1),
			precision: .day, takenDay: march10, source: .exif, exifDay: march10,
			addedAt: march10.adding(days: 1).startOfDay(in: calendar).addingTimeInterval(9 * 3600))
		let widgetCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		let widget = UUID()
		let person = BackupPerson(
			Person(
				id: UUID(), name: "Mia", birthday: createdDate, appPicId: legacy.appPicId, widgetPicId: widget, isOnWidget: true,
				createdDate: createdDate, originalPicId: legacy.originalPicId, appPicCrop: legacy.appPicCrop, widgetPicCrop: widgetCrop,
				photos: [legacy, taken]))
		let birthDay = CalendarDay(date: createdDate, calendar: calendar)
		XCTAssertEqual(
			PersonPhoto.primary(of: [legacy, taken], birthday: birthDay, today: march10, calendar: calendar), taken,
			"Ranked anew on March 10, the March 10 photo would win")

		let restored = try person.restorable(today: march10, calendar: calendar)

		XCTAssertEqual(restored.photos?.first { $0.id == legacy.id }?.source, .legacy)
		XCTAssertEqual(restored.appPicId, legacy.appPicId)
		XCTAssertEqual(restored.originalPicId, legacy.originalPicId)
		XCTAssertEqual(restored.widgetPicId, widget, "The widget keeps the circle framed from it")
		XCTAssertEqual(restored.widgetPicCrop, widgetCrop)
	}
}

/// A backup made or restored where the photos rank differently from where the person was saved.
extension BackupCodecTests {
	/// Born at 00:30 UTC on June 15, 2010, and saved in UTC, where the photo at ten falls on June 15, 2020, after one taken
	/// on June 14, and stands for the person with a circle framed by hand; in Los Angeles they were born on June 14, where
	/// the June 14 photo, added later, would rank first. A backup made and restored there keeps the photo at ten and its
	/// circle; only one whose portrait file or timeline entry is gone hands both pictures to the June 14 photo.
	func testABackupKeepsTheStoredPrimaryPhotoAndItsCircleWhereverItRuns() throws {
		var utc = Calendar(identifier: .gregorian)
		utc.timeZone = .gmt
		var losAngeles = utc
		losAngeles.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
		let today = CalendarDay(year: 2026, month: 11, day: 28)
		let born = try XCTUnwrap(utc.date(from: DateComponents(year: 2010, month: 6, day: 15, minute: 30)))
		let added = Date(timeIntervalSince1970: 1_700_000_000)
		let atTen = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .age, ageYears: 10, source: .manual, addedAt: added)
		let june14 = PersonPhoto(
			id: UUID(), appPicId: UUID(), originalPicId: UUID(), appPicCrop: .whole, precision: .day,
			takenDay: CalendarDay(year: 2020, month: 6, day: 14), source: .manual, addedAt: added.addingTimeInterval(1))
		let widgetCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		let person = BackupPerson(
			Person(
				id: UUID(), name: "Mia", birthday: born, appPicId: atTen.appPicId, widgetPicId: UUID(), isOnWidget: true,
				createdDate: born, originalPicId: atTen.originalPicId, appPicCrop: atTen.appPicCrop, widgetPicCrop: widgetCrop,
				photos: [atTen, june14]))
		let photos = [atTen, june14]
		XCTAssertEqual(PersonPhoto.primary(of: photos, birthday: CalendarDay(date: born, calendar: utc), today: today, calendar: utc), atTen)
		let birthDayThere = CalendarDay(date: born, calendar: losAngeles)
		XCTAssertEqual(PersonPhoto.primary(of: photos, birthday: birthDayThere, today: today, calendar: losAngeles), june14)

		let exported = person.keepingPictures(Set(person.pictureIds), today: today, calendar: losAngeles)
		let restored = try person.restorable(today: today, calendar: losAngeles)

		for kept in [exported, restored] {
			XCTAssertEqual(kept.appPicId, atTen.appPicId)
			XCTAssertEqual(kept.widgetPicId, person.widgetPicId, "The circle framed by hand stays")
			XCTAssertEqual(kept.widgetPicCrop, widgetCrop)
		}

		let withoutFile = person.keepingPictures(Set(person.pictureIds).subtracting([atTen.appPicId]), today: today, calendar: losAngeles)
		var withoutEntry = person
		withoutEntry.photos = [BackupPersonPhoto(june14)]
		for handedOver in [withoutFile, try withoutEntry.restorable(today: today, calendar: losAngeles)] {
			XCTAssertEqual(handedOver.appPicId, june14.appPicId)
			XCTAssertEqual(handedOver.widgetPicId, june14.appPicId, "The widget shows the same photo as the app")
			XCTAssertNil(handedOver.widgetPicCrop)
		}
	}
}
