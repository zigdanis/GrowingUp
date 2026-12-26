import XCTest

/// Yields until `condition` holds, for work other tasks do on the main actor. The deadline only turns a hang into a
/// failure: a passing test never waits for it.
@MainActor
func yieldUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
	let deadline = ContinuousClock.now + .seconds(60)
	while !condition() {
		guard ContinuousClock.now < deadline else {
			XCTFail("The condition did not hold within 60 seconds", file: file, line: line)
			return
		}
		await Task.yield()
	}
}
