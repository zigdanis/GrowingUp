import UIKit

/// One feedback the Taptic Engine plays.
enum HapticFeedback: Equatable {
	/// A single tap of UIKit's impact style at `intensity`, from 0 to 1.
	case impact(UIImpactFeedbackGenerator.FeedbackStyle, intensity: Double)
	/// The faint tick of a value moving to the next one, as a picker's wheel gives.
	case selection
	case notification(UINotificationFeedbackGenerator.FeedbackType)
}
