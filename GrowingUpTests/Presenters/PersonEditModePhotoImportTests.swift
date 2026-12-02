import Core
import SwiftUI
import XCTest

@testable import GrowingUp

/// Several photos picked at once in the system picker land in the person's timeline framed centred, dated from their
/// files, without a crop step for each.
@MainActor
final class PersonEditModePhotoImportTests: XCTestCase {
	private let phone = CGSize(width: 300, height: 600)
	private let gateway = PersonsGatewaySpy()
	private let analytics = AnalyticsGatewaySpy()
	private let summer2020 = CalendarDay(year: 2020, month: 7, day: 14)
	private let spring2023 = CalendarDay(year: 2023, month: 4, day: 2)

	func testSeveralPhotosLandCentredWithTheirOwnDatesAndTheNewestShows() async throws {
		let mode = await makeMode(photoCount: 1)
		let before = Set(mode.editor.photos.map(\.id))

		mode.importPhotos([library(takenDay: summer2020), library(takenDay: spring2023), library(takenDay: nil)])
		XCTAssertEqual(mode.photoImport, PhotoImportProgress(total: 3))
		await finished(mode)

		let added = mode.editor.photos.filter { !before.contains($0.id) }
		XCTAssertEqual(added.count, 3)
		for photo in added {
			// An 800×600 photo on a 300×600 portrait screen: the screen-tall middle of it, as the crop step opens it.
			let crop = try XCTUnwrap(photo.appImage.crop)
			XCTAssertEqual(crop.minX, 0.3125, accuracy: 0.0001)
			XCTAssertEqual(crop.width, 0.375, accuracy: 0.0001)
			XCTAssertEqual(crop.minY, 0, accuracy: 0.0001)
			XCTAssertEqual(crop.height, 1, accuracy: 0.0001)
		}
		XCTAssertEqual(Set(added.compactMap(\.exifDay)), [summer2020, spring2023], "Each keeps the date in its own file")
		XCTAssertEqual(added.filter { !$0.isDated }.count, 1)
		let newest = try XCTUnwrap(mode.editor.orderedPhotos.last)
		XCTAssertTrue(newest.takenDay == nil && !before.contains(newest.id), "An undated photo counts as added today")
		XCTAssertEqual(mode.editor.selectedPhotoID, newest.id, "The newest of them shows")
		XCTAssertEqual(mode.statusMessage, "3 photos added, 1 without a date")
		XCTAssertEqual(analytics.events.filter { $0 == .photosImported(count: 3) }.count, 1)
		XCTAssertFalse(analytics.events.contains(.photoPicked(source: .photos)), "No photo of the batch counts as framed by hand")
		XCTAssertFalse(mode.isTransitioningPhoto)
		XCTAssertNil(mode.photoImport)
	}

	func testTheOriginalsWaitOnDiskRatherThanInMemory() async throws {
		let mode = await makeMode(photoCount: 1)
		let before = Set(mode.editor.photos.map(\.id))

		mode.importPhotos((0..<4).map { _ in library(takenDay: nil) })
		await finished(mode)

		let added = mode.editor.photos.filter { !before.contains($0.id) }
		XCTAssertEqual(added.count, 4)
		XCTAssertTrue(added.allSatisfy { $0.originalImage?.stagedOriginalURL != nil }, "Every original waits on disk for Done")
		XCTAssertTrue(added.allSatisfy { $0.originalImage?.uiImage == nil }, "No original stays decoded")
		await mode.loadPhoto()
		XCTAssertTrue(mode.isLoadedPhotoCurrent, "The photo shown loads back from disk")
	}

	func testAnImportStopsWhereThePersonHasNoRoomLeft() async throws {
		let mode = await makeMode(photoCount: Constants.photosPerPersonLimit - 2)

		mode.importPhotos((0..<5).map { _ in library(takenDay: nil) })
		XCTAssertEqual(mode.photoImport?.total, 2, "Only as many as fit are loaded")
		await finished(mode)

		XCTAssertEqual(mode.editor.photos.count, Constants.photosPerPersonLimit)
		XCTAssertEqual(mode.statusMessage, "2 photos added, 2 without a date")
	}

	func testAPhotoThatFailsToLoadIsSkipped() async throws {
		let mode = await makeMode(photoCount: 1)

		mode.importPhotos([
			library(takenDay: summer2020), LibraryPhoto { throw CocoaError(.fileReadCorruptFile) }, library(takenDay: nil)
		])
		await finished(mode)

		XCTAssertEqual(mode.editor.photos.count, 3)
		XCTAssertEqual(mode.statusMessage, "2 of 3 photos added, 1 without a date")
		XCTAssertEqual(analytics.events.filter { $0 == .photosImported(count: 2) }.count, 1)
	}

	func testStoppingKeepsThePhotosAlreadyAdded() async throws {
		let mode = await makeMode(photoCount: 1)
		let gate = AsyncStream.makeStream(of: Void.self)
		let image = photo()
		let held = LibraryPhoto {
			for await _ in gate.stream { break }
			return PickedPhoto(image: image, takenDay: nil, dateSource: .exif)
		}

		mode.importPhotos([library(takenDay: summer2020), held, library(takenDay: spring2023)])
		let deadline = Date().addingTimeInterval(10)
		while mode.photoImport?.done != 1, Date() < deadline { try? await Task.sleep(for: .milliseconds(5)) }
		mode.stopImportingPhotos()
		gate.continuation.yield()
		await finished(mode)

		XCTAssertEqual(mode.editor.photos.count, 2, "The first photo stays; the one loading when Stop came and the rest do not")
		XCTAssertEqual(mode.editor.selectedPhoto?.takenDay, summer2020, "The one photo added shows")
		XCTAssertEqual(mode.statusMessage, "1 of 3 photos added")
	}

	func testStopInterruptsAPhotoStillDownloadingAndCancelWaitsForTheImport() async throws {
		let mode = await makeMode(photoCount: 1)
		let downloading = LibraryPhoto {
			try await Task.sleep(for: .seconds(60))
			return PickedPhoto(image: UIImage())
		}

		mode.editor.name = "Renamed"
		XCTAssertTrue(mode.canSave)
		mode.importPhotos([downloading, library(takenDay: nil)])
		XCTAssertTrue(mode.isImportingPhotos)
		XCTAssertFalse(mode.canCancel, "Cancel would drop the draft from under the import")
		XCTAssertFalse(mode.canSave, "Done waits for the photos just accepted")
		let stopped = Date()
		mode.stopImportingPhotos()
		await finished(mode)

		XCTAssertLessThan(Date().timeIntervalSince(stopped), 5, "Stop doesn't wait for the download")
		XCTAssertEqual(mode.editor.photos.count, 1)
		XCTAssertEqual(mode.statusMessage, "0 of 2 photos added")
		XCTAssertTrue(mode.canCancel)
	}

	func testAnImportAbandonedWithTheEditModeIsNeitherShownNorCounted() async throws {
		let mode = await makeMode(photoCount: 1)
		let shown = mode.editor.selectedPhotoID
		let gate = AsyncStream.makeStream(of: Void.self)
		let image = photo()
		let held = LibraryPhoto {
			for await _ in gate.stream { break }
			return PickedPhoto(image: image, takenDay: nil, dateSource: .exif)
		}

		mode.importPhotos([library(takenDay: summer2020), held])
		let deadline = Date().addingTimeInterval(10)
		while mode.photoImport?.done != 1, Date() < deadline { try? await Task.sleep(for: .milliseconds(5)) }
		mode.abandonImport()
		gate.continuation.yield()
		await finished(mode)
		mode.importPhotos([library(takenDay: spring2023), library(takenDay: nil)])

		XCTAssertNil(mode.photoImport, "A session that ended takes no new import")
		XCTAssertEqual(mode.editor.selectedPhotoID, shown)
		XCTAssertNil(mode.statusMessage)
		XCTAssertFalse(analytics.events.contains { if case .photosImported = $0 { true } else { false } })
	}

	func testAPhotoStoppedBeforeItsOriginalIsWrittenLeavesNoFile() async throws {
		let mode = await makeMode(photoCount: 1)
		let editor = mode.editor
		let framed = FramedPhoto.whole(photo())

		let stopped = Task {
			withUnsafeCurrentTask { $0?.cancel() }
			return await editor.importPhoto(framed)
		}

		let added = await stopped.value
		XCTAssertNil(added)
		XCTAssertEqual(editor.photos.count, 1)
		let staged = (try? FileManager.default.contentsOfDirectory(atPath: editor.stagedOriginals.directory.path)) ?? []
		XCTAssertTrue(staged.isEmpty, "Nothing was written for it")
	}

	func testNothingIsAddedWhenNoPhotoLoads() async throws {
		let mode = await makeMode(photoCount: 1)
		let shown = mode.editor.selectedPhotoID

		mode.importPhotos([LibraryPhoto { throw CocoaError(.fileReadCorruptFile) }, LibraryPhoto { throw CancellationError() }])
		await finished(mode)

		XCTAssertEqual(mode.editor.photos.count, 1)
		XCTAssertEqual(mode.editor.selectedPhotoID, shown)
		XCTAssertEqual(mode.statusMessage, "0 of 2 photos added")
		XCTAssertFalse(analytics.events.contains { if case .photosImported = $0 { true } else { false } })
	}

	// MARK: - Helpers

	private func finished(_ mode: PersonEditModePresenter, file: StaticString = #filePath, line: UInt = #line) async {
		let deadline = Date().addingTimeInterval(10)
		while mode.photoImport != nil, Date() < deadline {
			try? await Task.sleep(for: .milliseconds(5))
		}
		XCTAssertNil(mode.photoImport, "The import finished", file: file, line: line)
	}

	private func library(takenDay: CalendarDay?) -> LibraryPhoto {
		let image = photo()
		return LibraryPhoto { PickedPhoto(image: image, takenDay: takenDay, dateSource: .exif) }
	}

	private func photo() -> UIImage {
		let format = UIGraphicsImageRendererFormat.default()
		format.scale = 1
		return UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600), format: format).image { context in
			UIColor.systemTeal.setFill()
			context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
		}
	}

	private func makeMode(photoCount: Int) async -> PersonEditModePresenter {
		var person = Person.createPerson()
		person.birthday = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		person.photos = (0..<photoCount).map { index in
			PersonPhoto(id: UUID(), appPicId: UUID(), addedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)))
		}
		person.appPicId = person.photos.last?.appPicId
		gateway.fetchPersonsResultToBeReturned = .success([person])
		gateway.editPersonResultToBeReturned = .success(person)
		let load: (PersonImage) async throws -> UIImage = { _ in self.photo() }
		let configurator = SceneConfigurator(gateway: gateway, loadImage: load, loadOriginal: load, analytics: analytics)
		let editor = configurator.editor(person: person, onMutation: { _ in })
		let mode = PersonEditModePresenter(editor: editor, now: Date.init, calendar: .current, locale: Locale(identifier: "en"), onCancel: {})
		await editor.load()
		mode.updateCanvas(phone, safeAreaInsets: EdgeInsets())
		return mode
	}
}
