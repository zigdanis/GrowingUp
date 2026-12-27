import CoreData
import XCTest

@testable import Core

/// Work on a background context through `CoreDataStack.perform(holding:_:)`.
final class CoreDataStackTests: XCTestCase {
	func testPerformPassesCoreErrorsOnAndWrapsOthers() async throws {
		let stack = InMemoryCoreDataStack()
		do {
			try await stack.perform { _ in throw CoreError.missingValue }
			XCTFail("The error of the work must reach the caller")
		} catch {
			XCTAssertEqual(error as? CoreError, .missingValue)
		}
		do {
			try await stack.perform { _ in throw CocoaError(.fileWriteOutOfSpace) }
			XCTFail("The error of the work must reach the caller")
		} catch {
			let wrapped = try XCTUnwrap(error as? CoreError)
			XCTAssertEqual(wrapped.underlyingDomain, NSCocoaErrorDomain)
			XCTAssertEqual(wrapped.underlyingCode, CocoaError.fileWriteOutOfSpace.rawValue)
		}
	}

	func testPerformThrowsALoadFailureUnchangedWithoutRunningTheWork() async {
		let expected = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError)
		let stack = CoreDataStackImplementation(makeContainer: { throw expected })
		do {
			try await stack.perform { _ in XCTFail("There is no store to work on") }
			XCTFail("The load failure must reach the caller")
		} catch {
			XCTAssertEqual(error as NSError, expected)
		}
	}

	func testPerformHoldsTheLockOnlyWhileTheWorkRuns() async throws {
		let stack = InMemoryCoreDataStack()
		let lock = NSLock()
		let wasFree = try await stack.perform(holding: lock) { _ in
			let isFree = lock.try()
			if isFree { lock.unlock() }
			return isFree
		}
		XCTAssertFalse(wasFree)
		do {
			try await stack.perform(holding: lock) { _ in throw CoreError.missingValue }
			XCTFail("The error of the work must reach the caller")
		} catch {
			XCTAssertEqual(error as? CoreError, .missingValue)
		}
		XCTAssertTrue(becomesFree(lock), "A failure must not keep the lock")
	}

	/// Waits a little, as the caller may hear of the result a moment before the lock is released.
	private func becomesFree(_ lock: NSLock) -> Bool {
		guard lock.lock(before: Date(timeIntervalSinceNow: 30)) else { return false }
		lock.unlock()
		return true
	}
}
