import Foundation
import Observation

/// The confetti and haptics of a birthday on a person's page: when they begin, how long they last, and what ends both or
/// only the haptics.
///
/// All pages share one `Haptics`, so a page stops them only while it is the one that started them.
@MainActor
@Observable
final class BirthdayCelebration {
	/// How many times the page has come to show a birthday; each new number asks for a new burst, which `begin` starts.
	private(set) var number = 0
	/// When the falling confetti started; nil when none falls.
	private(set) var burst: Date?
	private var isBirthdayShown = false
	private var isPlayingHaptics = false

	/// Takes in whether the page shows a birthday to celebrate now. Only its appearing counts, so repeated updates never
	/// restart a burst.
	func update(isBirthdayShown: Bool) {
		if isBirthdayShown, !self.isBirthdayShown {
			number += 1
		}
		self.isBirthdayShown = isBirthdayShown
	}

	/// Starts the confetti of the current number, with haptics in step while the page `isFelt`. Reduce Motion gets neither.
	func begin(at start: Date, reduceMotion: Bool, isFelt: Bool, haptics: any Haptics) {
		burst = reduceMotion ? nil : start
		// The confetti's own style and start, so every pop and burst is felt as it is seen.
		if !reduceMotion, isFelt {
			haptics.celebrate(ConfettiStyle(celebration: number), startedAt: start)
			isPlayingHaptics = true
		} else {
			quiet(haptics)
		}
	}

	/// Stops the haptics and lets the confetti fall to its end.
	func quiet(_ haptics: any Haptics) {
		guard isPlayingHaptics else { return }
		isPlayingHaptics = false
		haptics.stopCelebrating()
	}

	/// Ends the confetti and the haptics.
	func end(_ haptics: any Haptics) {
		burst = nil
		quiet(haptics)
	}
}
