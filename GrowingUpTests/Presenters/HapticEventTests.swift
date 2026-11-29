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
		let throttled: [HapticEvent: TimeInterval] = [
			.slotSwapped: 0.12, .timeRulerStep: 0.035, .timeRulerPhoto: 0.08, .timeRulerBirthday: 0.12, .timeRulerToday: 0.15
		]
		for event in HapticEvent.allCases {
			XCTAssertEqual(event.minimumInterval, throttled[event] ?? 0, "\(event)")
		}
	}

	func testTheTimeRulerTicksAndKnocksOnItsMarks() {
		XCTAssertEqual(HapticEvent.timeRulerStep.feedback, .selection)
		XCTAssertEqual(HapticEvent.timeRulerPhoto.feedback, .impact(.soft, intensity: 0.7))
		XCTAssertEqual(HapticEvent.timeRulerBirthday.feedback, .impact(.rigid, intensity: 0.65))
		XCTAssertEqual(HapticEvent.timeRulerToday.feedback, .impact(.medium, intensity: 0.75))
	}

	func testALiftedTileKeepsTheMosaicsMediumImpact() {
		XCTAssertEqual(HapticEvent.reorderLifted.feedback, .impact(.medium, intensity: 1))
	}

	func testOutcomesUseTheSystemNotifications() {
		XCTAssertEqual(HapticEvent.saved.feedback, .notification(.success))
		XCTAssertEqual(HapticEvent.removalConfirmationShown.feedback, .notification(.warning))
		XCTAssertEqual(HapticEvent.failure.feedback, .notification(.error))
		XCTAssertEqual(HapticEvent.slotSwapped.feedback, .selection)
	}
}
