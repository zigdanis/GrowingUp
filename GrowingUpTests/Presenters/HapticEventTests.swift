import XCTest

@testable import GrowingUp

final class HapticEventTests: XCTestCase {
	func testEveryEventPlaysAFeedbackWithinTheEnginesRange() {
		for event in HapticEvent.allCases {
			guard case .impact(_, let intensity) = event.feedback else { continue }
			XCTAssertTrue((0...1).contains(intensity), "\(event)")
		}
	}

	func testOnlyASwappedSlotAndTheTimeRulerAreThrottled() {
		let throttled: Set<HapticEvent> = [.slotSwapped, .timeRulerStep, .timeRulerPhoto, .timeRulerBirthday, .timeRulerToday]
		for event in HapticEvent.allCases {
			XCTAssertEqual(event.minimumInterval > 0, throttled.contains(event), "\(event)")
		}
	}
}
