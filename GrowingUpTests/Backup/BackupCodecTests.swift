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

	func testATimelineWithAnUnreadableValueIsNotABackup() throws {
		let dated = timelinePhoto(.day, on: CalendarDay(year: 2023, month: 4, day: 5))
		var emptyCrop = dated
		emptyCrop.appPicCrop = PhotoCrop(minX: 0, minY: 0, width: 0, height: 1)
		XCTAssertThrowsError(try BackupCodec.decode(BackupCodec.encode(timelineDocument([emptyCrop])))) {
			XCTAssertEqual($0 as? BackupError, .notABackup)
		}
		var missingFile = timelineDocument([dated])
		missingFile.photos.removeAll { $0.name.hasPrefix(dated.appPicId.uuidString) }
		XCTAssertThrowsError(try BackupCodec.decode(BackupCodec.encode(missingFile))) { XCTAssertEqual($0 as? BackupError, .notABackup) }
		for (key, value) in [("takenDay", "2023-02-30"), ("exifDay", "2023-02-30"), ("precision", "week"), ("source", "guess")] {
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

		let kept = person.keepingPictures([widget])

		XCTAssertEqual(kept.photos, [])
		XCTAssertNil(kept.appPicId)
		XCTAssertEqual(kept.widgetPicId, widget, "The widget picture alone still shows the person")
		XCTAssertEqual(kept.widgetPicCrop, crop)
	}

	/// Each photo is kept once and at most `Constants.photosPerPersonLimit`; once the main picture's file is gone, the
	/// latest photo left takes its place, and the widget shows that photo's picture rather than a circle of another one.
	func testKeptPicturesRepairTheTimelineAndHandAMissingPrimaryToTheLatestPhoto() throws {
		let older = timelinePhoto(.day, on: CalendarDay(year: 2021, month: 4, day: 5))
		let newer = timelinePhoto(.day, on: CalendarDay(year: 2023, month: 4, day: 5))
		let extra = (0..<Constants.photosPerPersonLimit).map { _ in timelinePhoto(.year, on: CalendarDay(year: 2020, month: 1, day: 1)) }
		var person = try XCTUnwrap(timelineDocument([older, newer] + extra).people.first)
		person.appPicId = newer.appPicId
		person.widgetPicId = UUID()
		person.widgetPicCrop = PhotoCrop(minX: 0.2, minY: 0.1, width: 0.5, height: 0.375)
		person.photos?.append(BackupPersonPhoto(older))

		let kept = person.keepingPictures(Set(person.pictureIds))
		XCTAssertEqual(kept.photos?.count, Constants.photosPerPersonLimit)
		XCTAssertEqual(kept.photos?.filter { $0.id == older.id }.count, 1)
		XCTAssertEqual(kept.appPicId, newer.appPicId)
		XCTAssertEqual(kept.widgetPicId, person.widgetPicId, "The circle of a primary photo still kept stays")

		let withoutNewer = person.keepingPictures(Set(person.pictureIds).subtracting([newer.appPicId]))
		XCTAssertFalse(withoutNewer.photos?.contains { $0.id == newer.id } ?? true)
		XCTAssertEqual(withoutNewer.appPicId, older.appPicId)
		XCTAssertEqual(withoutNewer.originalPicId, older.originalPicId)
		XCTAssertEqual(withoutNewer.widgetPicId, older.appPicId, "The widget shows the same photo as the app")
		XCTAssertNil(withoutNewer.widgetPicCrop)
	}
}
