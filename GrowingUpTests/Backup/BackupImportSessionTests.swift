import Core
import XCTest

@testable import GrowingUp

@MainActor
final class BackupImportSessionTests: XCTestCase {
	private let backup = LoadedBackup(
		document: BackupDocument(createdAt: Date(), appVersion: "1", deviceModel: "iPhone", people: [], photos: []), photoFiles: [:])
	private var removals = 0
	private lazy var session = BackupImportSession { [unowned self] in removals += 1 }

	func testAReadFileKeepsItsFilesWhileItWaitsForAnAnswer() async {
		let result = await session.read {
			XCTAssertTrue(session.isReading)
			return backup
		}
		XCTAssertNotNil(try? result?.get())
		XCTAssertFalse(session.isBusy)
		XCTAssertEqual(session.pending?.source, .file)
		session.pending = nil
		XCTAssertEqual(removals, 0, "The confirmation closing only forgets the question")
		session.cancel()
		XCTAssertEqual(removals, 1)
	}

	func testAFailedReadCleansUpAndSaysWhy() async {
		let result = await session.read { throw BackupError.notABackup }
		XCTAssertThrowsError(try result?.get()) { XCTAssertEqual($0 as? BackupError, .notABackup) }
		XCTAssertNil(session.pending)
		XCTAssertEqual(removals, 1)
	}

	func testAFileReadForAClosedSheetIsNeverOfferedAndGoesOnceItIsRead() async {
		let result = await session.read {
			session.abandon()
			XCTAssertEqual(removals, 0, "The read still needs its files")
			return backup
		}
		XCTAssertNil(result)
		XCTAssertNil(session.pending)
		XCTAssertEqual(removals, 1)
	}

	func testAnICloudBackupAsksFirstOnlyWhenToldTo() async {
		let offered = await session.load("offer", asksFirst: false) {
			XCTAssertEqual(session.loadingCandidateID, "offer")
			return backup
		}
		XCTAssertNotNil(try? offered?.get())
		XCTAssertNil(session.loadingCandidateID)
		XCTAssertNil(session.pending)

		_ = await session.load("listed", asksFirst: true) { backup }
		XCTAssertEqual(session.pending?.source, .icloud)
		XCTAssertEqual(removals, 0)
	}

	func testAnICloudBackupLoadedForAClosedSheetIsNotOffered() async {
		let result = await session.load("listed", asksFirst: true) {
			session.abandon()
			return backup
		}
		XCTAssertNil(result)
		XCTAssertNil(session.pending)
		XCTAssertEqual(removals, 2, "Once as the sheet closes, once for what was staged since")
	}

	func testAFailedICloudLoadIsToldEvenAfterTheSheetClosed() async {
		let result = await session.load("listed", asksFirst: true) {
			session.abandon()
			throw BackupError.photoUnavailable
		}
		XCTAssertThrowsError(try result?.get()) { XCTAssertEqual($0 as? BackupError, .photoUnavailable) }
		XCTAssertNil(session.loadingCandidateID)
	}

	func testARestoreKeepsItsFilesUntilItIsDone() async {
		_ = await session.read { backup }
		let task = session.restore { [unowned self] in
			session.cancel()
			session.abandon()
			XCTAssertNil(session.restore {}, "One restore runs at a time")
			XCTAssertEqual(removals, 0)
		}
		XCTAssertTrue(session.isRestoring)
		XCTAssertNil(session.pending)
		await task?.value
		XCTAssertFalse(session.isRestoring)
		XCTAssertEqual(removals, 1)
	}

	func testABackupThatCannotBeRestoredGoesAtOnce() async {
		_ = await session.read { backup }
		session.refuse()
		XCTAssertNil(session.pending)
		XCTAssertEqual(removals, 1)
	}
}
