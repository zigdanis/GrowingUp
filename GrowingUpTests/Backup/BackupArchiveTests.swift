import XCTest

@testable import Core
@testable import GrowingUp

final class BackupArchiveTests: XCTestCase {
	private var library: BackupLibraryFixture!
	private var archive: BackupArchive!

	override func setUpWithError() throws {
		library = try BackupLibraryFixture()
		archive = BackupArchive(directory: library.root.appendingPathComponent("Archives", isDirectory: true))
	}

	override func tearDownWithError() throws {
		try library.remove()
	}

	private func snapshot() async throws -> LibrarySnapshot {
		let picture = UUID()
		try library.addPerson(name: "Mia", order: 1, appPic: picture, files: ["\(picture.uuidString).png": "picture"])
		try library.addPerson(name: "Leo", order: 2)
		return try await library.gateway.snapshot(
			createdAt: Date(timeIntervalSince1970: 1_800_000_000), appVersion: "3.2 (50)", deviceModel: "iPhone")
	}

	/// Zips `folder` as Foundation does for Files, with the folder itself at the top of the zip.
	private func zip(_ folder: URL) throws -> URL {
		let destination = library.root.appendingPathComponent("\(UUID().uuidString).zip")
		var coordinationError: NSError?
		var copyError: Error?
		NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordinationError) { zip in
			do { try FileManager.default.copyItem(at: zip, to: destination) } catch { copyError = error }
		}
		if let error = coordinationError ?? copyError { throw error }
		return destination
	}

	func testAnExportOpensAgainWithEveryPersonAndPhoto() async throws {
		let snapshot = try await snapshot()
		let url = try archive.export(snapshot)
		XCTAssertEqual(url.lastPathComponent, BackupArchive.fileName(for: snapshot.document.createdAt))
		XCTAssertTrue(url.lastPathComponent.hasPrefix("GrowingUp-backup-"))

		let opened = try archive.open(url)

		// Dates travel to the millisecond, so the people compare without them.
		XCTAssertEqual(opened.document.people.map(\.id), snapshot.document.people.map(\.id))
		XCTAssertEqual(opened.document.people.map(\.appPicId), snapshot.document.people.map(\.appPicId))
		XCTAssertEqual(opened.document.photos, snapshot.document.photos)
		let photo = try XCTUnwrap(snapshot.document.photos.first)
		XCTAssertEqual(try Data(contentsOf: XCTUnwrap(opened.photoFiles[photo.file])), Data("picture".utf8))
	}

	func testAnUnpackedBackupZippedAgainStillOpensAndOtherFilesAreIgnored() async throws {
		let snapshot = try await snapshot()
		let folder = library.root.appendingPathComponent("GrowingUp backup", isDirectory: true)
		try BackupFolder(url: folder).write(snapshot)
		try Data("notes".utf8).write(to: folder.appendingPathComponent("notes.txt"))

		let opened = try archive.open(zip(folder))

		XCTAssertEqual(opened.document.people.map(\.name), ["Mia", "Leo"])
		let unpacked = try XCTUnwrap(opened.photoFiles.values.first).deletingLastPathComponent().deletingLastPathComponent()
		XCTAssertFalse(FileManager.default.fileExists(atPath: unpacked.appendingPathComponent("notes.txt").path))
	}

	func testAFileThatIsNoBackupIsSaidToBeOne() throws {
		let folder = library.root.appendingPathComponent("Holiday", isDirectory: true)
		try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		try Data("photo".utf8).write(to: folder.appendingPathComponent("beach.png"))
		let text = library.root.appendingPathComponent("notes.zip")
		try Data("not a zip".utf8).write(to: text)
		for url in [try zip(folder), text] {
			XCTAssertThrowsError(try archive.open(url)) { XCTAssertEqual($0 as? BackupError, .notABackup) }
		}
	}

	func testABackupMissingAPhotoIsNotOpened() async throws {
		let snapshot = try await snapshot()
		let folder = library.root.appendingPathComponent("Broken", isDirectory: true)
		try BackupFolder(url: folder).write(snapshot)
		let photos = folder.appendingPathComponent(BackupFolder.photosFolderName)
		for name in try FileManager.default.contentsOfDirectory(atPath: photos.path) {
			try Data("damaged".utf8).write(to: photos.appendingPathComponent(name))
		}
		XCTAssertThrowsError(try archive.open(zip(folder))) { XCTAssertEqual($0 as? BackupError, .photoUnavailable) }
	}

	func testABackupLargerThanTheFreeSpaceIsNotUnpacked() async throws {
		let url = try archive.export(try await snapshot())
		let small = BackupArchive(directory: archive.directory.appendingPathComponent("Small"), freeSpace: { _ in 3 })
		XCTAssertThrowsError(try small.open(url)) { XCTAssertEqual($0 as? BackupError, .tooLarge) }
	}

	func testTheDocumentCountsTowardTheLimitToo() async throws {
		let snapshot = try await snapshot()
		let url = try archive.export(snapshot)
		let documentSize = try BackupCodec.encode(snapshot.document).count
		// Room for the document but not for the photo after it: unpacking fails cleanly instead of overflowing.
		let room = UInt64(documentSize) * 2
		let tight = BackupArchive(directory: archive.directory.appendingPathComponent("Tight"), freeSpace: { _ in room })
		XCTAssertThrowsError(try tight.open(url)) { XCTAssertEqual($0 as? BackupError, .tooLarge) }
	}

	func testAnExportFillsTheFreeSpaceAndAnImportKeepsHalfForTheRestore() async throws {
		let snapshot = try await snapshot()
		let documentSize = try BackupCodec.encode(snapshot.document).count
		let photoSizes = try Set(snapshot.photoSources.values).reduce(0) { total, url in
			total + (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0)
		}
		let size = UInt64(documentSize + photoSizes)

		let exact = BackupArchive(directory: archive.directory.appendingPathComponent("Exact"), freeSpace: { _ in size })
		let url = try exact.export(snapshot)
		let roomy = BackupArchive(directory: archive.directory.appendingPathComponent("Roomy"), freeSpace: { _ in size * 2 })
		XCTAssertNoThrow(try roomy.open(url), "Unpacking leaves as much room again for the restore to copy the photos")
		XCTAssertThrowsError(try exact.open(url)) { XCTAssertEqual($0 as? BackupError, .tooLarge) }

		let under = BackupArchive(directory: archive.directory.appendingPathComponent("Under"), freeSpace: { _ in size - 1 })
		XCTAssertThrowsError(try under.export(snapshot)) { XCTAssertEqual($0 as? BackupError, .tooLarge) }
		let exports = under.directory.appendingPathComponent("Export")
		XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: exports.path), [], "No partial file is left")
	}

	func testTheVolumesFreeSpaceIsTheBound() async throws {
		XCTAssertGreaterThan(try BackupArchive.freeSpace(in: FileManager.default.temporaryDirectory), 0)
		let url = try archive.export(try await snapshot())
		XCTAssertNoThrow(try archive.open(url), "A library backs up and opens again with no fixed size in the way")
		let full = BackupArchive(directory: archive.directory.appendingPathComponent("Full"), freeSpace: { _ in 0 })
		let snapshot = try await snapshot()
		XCTAssertThrowsError(try full.export(snapshot)) { XCTAssertEqual($0 as? BackupError, .tooLarge) }
	}

	func testRemovingAllLeavesNothingBehind() async throws {
		_ = try archive.export(try await snapshot())
		archive.removeAll()
		XCTAssertFalse(FileManager.default.fileExists(atPath: archive.directory.path))
	}
}
