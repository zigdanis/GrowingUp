import UIKit

/// The device's Taptic Engine. UIKit's feedback generators play the app's events, each kept warm after it plays so a
/// quick next one lands on time; `BirthdayHapticEngine` plays the birthday celebrations.
@MainActor
final class SystemHaptics: Haptics {
	private var impacts: [UIImpactFeedbackGenerator.FeedbackStyle: UIImpactFeedbackGenerator] = [:]
	private let selection = UISelectionFeedbackGenerator()
	private let notification = UINotificationFeedbackGenerator()
	private let birthday = BirthdayHapticEngine()
	private var throttle = HapticThrottle()

	func play(_ event: HapticEvent) {
		guard throttle.allows(event, at: Date()) else { return }
		switch event.feedback {
		case .impact(let style, let intensity):
			let generator = impactGenerator(for: style)
			generator.impactOccurred(intensity: intensity)
			generator.prepare()
		case .selection:
			selection.selectionChanged()
			selection.prepare()
		case .notification(let outcome):
			notification.notificationOccurred(outcome)
			notification.prepare()
		}
	}

	func celebrate(_ style: ConfettiStyle, startedAt start: Date) {
		birthday.play(BirthdayHapticPattern.pulses(for: style), startedAt: start)
	}

	func stopCelebrating() {
		birthday.stop()
	}

	/// One generator per style, made the first time it plays.
	private func impactGenerator(for style: UIImpactFeedbackGenerator.FeedbackStyle) -> UIImpactFeedbackGenerator {
		if let generator = impacts[style] { return generator }
		let generator = UIImpactFeedbackGenerator(style: style)
		impacts[style] = generator
		return generator
	}
}
