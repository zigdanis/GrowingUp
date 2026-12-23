import XCTest

@testable import GrowingUp

@MainActor
final class FileExportSessionTests: XCTestCase {
	private let file = URL(fileURLWithPath: "/tmp/export.zip")
	private var removals = 0
	private lazy var session = FileExportSession { [unowned self] in removals += 1 }

	func testAWrittenFileIsReadyUntilTheShareSheetCloses() async throws {
		let result = await session.run {
			XCTAssertEqual(session.state, .preparing)
			return file
		}
		XCTAssertEqual(try result?.get(), file)
		XCTAssertEqual(session.state, .ready(file))
		XCTAssertEqual(removals, 0)
		session.finish()
		XCTAssertEqual(session.state, .idle)
		XCTAssertEqual(removals, 1)
	}

	func testAFailedExportIsIdleAgainAndSaysWhy() async {
		let result = await session.run { throw CocoaError(.fileWriteOutOfSpace) }
		XCTAssertThrowsError(try result?.get()) { XCTAssertEqual(($0 as? CocoaError)?.code, .fileWriteOutOfSpace) }
		XCTAssertEqual(session.state, .idle)
		XCTAssertEqual(removals, 0)
	}

	func testAnExportWhoseSheetClosedCleansUpOnlyOnceItIsWritten() async {
		let result = await session.run {
			session.abandon()
			XCTAssertEqual(session.state, .preparing, "No new export starts into the folder cleanup empties")
			XCTAssertEqual(removals, 0)
			return file
		}
		XCTAssertNil(result)
		XCTAssertEqual(session.state, .idle)
		XCTAssertEqual(removals, 1)
	}

	func testAFailureNobodyIsLeftToSeeIsNotTold() async {
		let result = await session.run {
			session.abandon()
			throw CocoaError(.fileWriteOutOfSpace)
		}
		XCTAssertNil(result)
		XCTAssertEqual(session.state, .idle)
		XCTAssertEqual(removals, 1)
	}

	func testOnlyOneExportIsWrittenAtATime() async {
		_ = await session.run {
			let second = await session.run {
				XCTFail("The first export is still being written")
				return file
			}
			XCTAssertNil(second)
			session.finish()
			XCTAssertEqual(session.state, .preparing)
			return file
		}
		XCTAssertEqual(session.state, .ready(file))
		XCTAssertEqual(removals, 0)
	}

	func testAFinishedFileTheSheetNoLongerShowsGoesAtOnce() async {
		_ = await session.run { file }
		session.abandon()
		XCTAssertEqual(session.state, .idle)
		XCTAssertEqual(removals, 1)
	}
}
