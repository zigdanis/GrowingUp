import Foundation
@testable import GrowingUp

/// Records the birthday haptics a page asks for.
@MainActor
final class CelebrationHapticsSpy: Haptics {
	private(set) var styles: [ConfettiStyle] = []
	private(set) var starts: [Date] = []
	private(set) var stops = 0

	func play(_ event: HapticEvent) {}

	func celebrate(_ style: ConfettiStyle, startedAt start: Date) {
		styles.append(style)
		starts.append(start)
	}

	func stopCelebrating() {
		stops += 1
	}
}
